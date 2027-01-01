package homework

import (
	"context"
	"errors"
	"fmt"
	"time"

	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

// Repository — доступ к данным домашних заданий.
type Repository struct{ db *gorm.DB }

// NewRepository создаёт репозиторий домашних заданий.
func NewRepository(db *gorm.DB) *Repository { return &Repository{db: db} }

// DB возвращает соединение для транзакций.
func (r *Repository) DB() *gorm.DB { return r.db }

// TeacherGroupExists — группа центра, преподаватель которой staffID.
func (r *Repository) TeacherGroupExists(ctx context.Context, tx *gorm.DB, centerID, staffID, groupID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("groups").Where("id = ? AND center_id = ? AND teacher_id = ?", groupID, centerID, staffID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("homework: teacher group: %w", err)
	}
	return n > 0, nil
}

// TeacherHomework — задание группы преподавателя; nil — нет.
func (r *Repository) TeacherHomework(ctx context.Context, tx *gorm.DB, centerID, staffID, hwID int64) (*Homework, error) {
	var h Homework
	err := tx.WithContext(ctx).Table("homeworks").Select("homeworks.*").
		Joins("JOIN groups g ON g.id = homeworks.group_id").
		Where("homeworks.id = ? AND homeworks.center_id = ? AND g.teacher_id = ?", hwID, centerID, staffID).Take(&h).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("homework: teacher homework: %w", err)
	}
	return &h, nil
}

// LessonInGroup — занятие принадлежит группе.
func (r *Repository) LessonInGroup(ctx context.Context, tx *gorm.DB, lessonID, groupID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("lessons").Where("id = ? AND group_id = ?", lessonID, groupID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("homework: lesson: %w", err)
	}
	return n > 0, nil
}

// Create сохраняет задание.
func (r *Repository) Create(ctx context.Context, tx *gorm.DB, h *Homework) error {
	if err := tx.WithContext(ctx).Create(h).Error; err != nil {
		return fmt.Errorf("homework: create: %w", err)
	}
	return nil
}

// GroupHomeworks — задания группы центра, новые первыми: страница и общее число.
func (r *Repository) GroupHomeworks(ctx context.Context, centerID, groupID int64, p httpx.Page) ([]Homework, int64, error) {
	q := r.db.WithContext(ctx).Model(&Homework{}).Where("center_id = ? AND group_id = ?", centerID, groupID)
	var total int64
	if err := q.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return nil, 0, fmt.Errorf("homework: count: %w", err)
	}
	rows := []Homework{}
	if err := q.Order("created_at DESC, id DESC").Limit(p.PageSize).Offset(p.Offset()).Find(&rows).Error; err != nil {
		return nil, 0, fmt.Errorf("homework: list: %w", err)
	}
	return rows, total, nil
}

// showGroupSQL — группа задания для ученика по его сдаче s (LEFT JOIN): 0 — сделать, 1 — на проверке, 2 — проверено.
const showGroupSQL = "CASE WHEN s.status IN ('reviewed', 'marked') THEN 2 WHEN s.status IN ('submitted', 'late') THEN 1 ELSE 0 END"

var showGroup = map[string]int{ShowTodo: 0, ShowReview: 1, ShowDone: 2}

// StudentHomeworks — задания группы для ученика: фильтр по группе его сдачи (show; all — все), порядок — сначала
// «сделать» по ближнему сроку (без срока — ниже), затем «на проверке» и «проверено», внутри — новые первыми.
func (r *Repository) StudentHomeworks(ctx context.Context, centerID, groupID, studentID int64, show string, p httpx.Page) ([]Homework, int64, error) {
	q := r.db.WithContext(ctx).Table("homeworks h").
		Joins("LEFT JOIN homework_submissions s ON s.homework_id = h.id AND s.student_id = ?", studentID).
		Where("h.center_id = ? AND h.group_id = ?", centerID, groupID)
	if g, ok := showGroup[show]; ok {
		q = q.Where(showGroupSQL+" = ?", g)
	}
	var total int64
	if err := q.Session(&gorm.Session{}).Count(&total).Error; err != nil {
		return nil, 0, fmt.Errorf("homework: student count: %w", err)
	}
	rows := []Homework{}
	order := showGroupSQL + ", CASE WHEN " + showGroupSQL + " = 0 THEN h.deadline END ASC NULLS LAST, h.created_at DESC, h.id DESC"
	if err := q.Select("h.*").Order(order).Limit(p.PageSize).Offset(p.Offset()).Find(&rows).Error; err != nil {
		return nil, 0, fmt.Errorf("homework: student list: %w", err)
	}
	return rows, total, nil
}

// StudentCounts — число заданий группы по группам сдачи ученика.
func (r *Repository) StudentCounts(ctx context.Context, centerID, groupID, studentID int64) (HomeworkCounts, error) {
	var c HomeworkCounts
	err := r.db.WithContext(ctx).Table("homeworks h").
		Joins("LEFT JOIN homework_submissions s ON s.homework_id = h.id AND s.student_id = ?", studentID).
		Where("h.center_id = ? AND h.group_id = ?", centerID, groupID).
		Select("COUNT(*) AS all_count, " +
			"COUNT(*) FILTER (WHERE " + showGroupSQL + " = 0) AS todo, " +
			"COUNT(*) FILTER (WHERE " + showGroupSQL + " = 1) AS review, " +
			"COUNT(*) FILTER (WHERE " + showGroupSQL + " = 2) AS done").
		Scan(&c).Error
	if err != nil {
		return HomeworkCounts{}, fmt.Errorf("homework: student counts: %w", err)
	}
	return c, nil
}

// StudentHasFile — файл входит в сдачу этого ученика по этому заданию.
func (r *Repository) StudentHasFile(ctx context.Context, hwID, studentID, fileID int64) (bool, error) {
	var n int64
	err := r.db.WithContext(ctx).Table("homework_submission_files sf").
		Joins("JOIN homework_submissions s ON s.id = sf.submission_id").
		Where("s.homework_id = ? AND s.student_id = ? AND sf.file_id = ?", hwID, studentID, fileID).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("homework: student file: %w", err)
	}
	return n > 0, nil
}

// GroupStudents — ученики группы центра по имени.
func (r *Repository) GroupStudents(ctx context.Context, centerID, groupID int64) ([]studentRow, error) {
	var students []studentRow
	if err := r.db.WithContext(ctx).Table("students").Select("id, name").
		Where("center_id = ? AND group_id = ?", centerID, groupID).Order("name, id").Scan(&students).Error; err != nil {
		return nil, fmt.Errorf("homework: group students: %w", err)
	}
	return students, nil
}

// HomeworkSubmissions — все сдачи задания.
func (r *Repository) HomeworkSubmissions(ctx context.Context, hwID int64) ([]Submission, error) {
	var subs []Submission
	if err := r.db.WithContext(ctx).Where("homework_id = ?", hwID).Find(&subs).Error; err != nil {
		return nil, fmt.Errorf("homework: submissions: %w", err)
	}
	return subs, r.fillFiles(ctx, r.db, subs)
}

// StudentSubmissions — сдачи ученика по списку заданий.
func (r *Repository) StudentSubmissions(ctx context.Context, studentID int64, hwIDs []int64) ([]Submission, error) {
	var subs []Submission
	if len(hwIDs) == 0 {
		return subs, nil
	}
	if err := r.db.WithContext(ctx).Where("student_id = ? AND homework_id IN ?", studentID, hwIDs).Find(&subs).Error; err != nil {
		return nil, fmt.Errorf("homework: student submissions: %w", err)
	}
	return subs, r.fillFiles(ctx, r.db, subs)
}

// SubmissionForUpdate — сдача ученика под блокировкой; nil — строки нет.
func (r *Repository) SubmissionForUpdate(ctx context.Context, tx *gorm.DB, hwID, studentID int64) (*Submission, error) {
	var sub Submission
	err := tx.WithContext(ctx).Clauses(clause.Locking{Strength: "UPDATE"}).Where("homework_id = ? AND student_id = ?", hwID, studentID).Take(&sub).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("homework: submission: %w", err)
	}
	one := []Submission{sub}
	if err := r.fillFiles(ctx, tx, one); err != nil {
		return nil, err
	}
	return &one[0], nil
}

// fillFiles заполняет FileIDs сдач по порядку файлов.
func (r *Repository) fillFiles(ctx context.Context, db *gorm.DB, subs []Submission) error {
	if len(subs) == 0 {
		return nil
	}
	ids := make([]int64, len(subs))
	for i, s := range subs {
		ids[i] = s.ID
	}
	var rows []struct {
		SubmissionID int64
		FileID       int64
		Name         string
		ContentType  string
		SizeBytes    int64
	}
	if err := db.WithContext(ctx).Table("homework_submission_files sf").
		Select("sf.submission_id, sf.file_id, f.name, f.content_type, f.size_bytes").
		Joins("JOIN files f ON f.id = sf.file_id").
		Where("sf.submission_id IN ?", ids).Order("sf.submission_id, sf.position").Scan(&rows).Error; err != nil {
		return fmt.Errorf("homework: submission files: %w", err)
	}
	byID := map[int64][]int64{}
	byFile := map[int64][]SubmissionFile{}
	for _, r := range rows {
		byID[r.SubmissionID] = append(byID[r.SubmissionID], r.FileID)
		byFile[r.SubmissionID] = append(byFile[r.SubmissionID], SubmissionFile{ID: r.FileID, Name: r.Name, ContentType: r.ContentType, SizeBytes: r.SizeBytes})
	}
	for i := range subs {
		subs[i].FileIDs = byID[subs[i].ID]
		subs[i].Files = byFile[subs[i].ID]
	}
	return nil
}

// ReplaceSubmissionFiles заменяет набор файлов сдачи (пересдача заменяет ответ целиком).
func (r *Repository) ReplaceSubmissionFiles(ctx context.Context, tx *gorm.DB, submissionID int64, fileIDs []int64) error {
	db := tx.WithContext(ctx)
	if err := db.Exec("DELETE FROM homework_submission_files WHERE submission_id = ?", submissionID).Error; err != nil {
		return fmt.Errorf("homework: clear submission files: %w", err)
	}
	for i, id := range fileIDs {
		if err := db.Exec("INSERT INTO homework_submission_files (submission_id, file_id, position) VALUES (?, ?, ?)",
			submissionID, id, i+1).Error; err != nil {
			return fmt.Errorf("homework: add submission file: %w", err)
		}
	}
	return nil
}

// HomeworkHasFile сообщает, приложен ли файл к какой-либо сдаче задания.
func (r *Repository) HomeworkHasFile(ctx context.Context, hwID, fileID int64) (bool, error) {
	var n int64
	err := r.db.WithContext(ctx).Table("homework_submission_files f").
		Joins("JOIN homework_submissions s ON s.id = f.submission_id").
		Where("s.homework_id = ? AND f.file_id = ?", hwID, fileID).Count(&n).Error
	if err != nil {
		return false, fmt.Errorf("homework: has file: %w", err)
	}
	return n > 0, nil
}

// SaveSubmission сохраняет сдачу (создаёт или обновляет).
func (r *Repository) SaveSubmission(ctx context.Context, tx *gorm.DB, sub *Submission) error {
	if err := tx.WithContext(ctx).Save(sub).Error; err != nil {
		return fmt.Errorf("homework: save submission: %w", err)
	}
	return nil
}

// StudentInGroup — ученик центра состоит в группе.
func (r *Repository) StudentInGroup(ctx context.Context, tx *gorm.DB, centerID, groupID, studentID int64) (bool, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("students").Where("id = ? AND center_id = ? AND group_id = ?", studentID, centerID, groupID).Count(&n).Error; err != nil {
		return false, fmt.Errorf("homework: student in group: %w", err)
	}
	return n > 0, nil
}

// StudentGroup — группа ученика центра (nil — без группы); found=false — ученика нет.
func (r *Repository) StudentGroup(ctx context.Context, tenantID, studentID int64) (groupID *int64, found bool, err error) {
	var row struct {
		GroupID *int64 `gorm:"column:group_id"`
	}
	res := r.db.WithContext(ctx).Table("students").Select("group_id").Where("id = ? AND center_id = ?", studentID, tenantID).Scan(&row)
	if res.Error != nil {
		return nil, false, fmt.Errorf("homework: student: %w", res.Error)
	}
	return row.GroupID, res.RowsAffected > 0, nil
}

// GroupHomework — задание группы центра; nil — нет.
func (r *Repository) GroupHomework(ctx context.Context, tx *gorm.DB, centerID, groupID, hwID int64) (*Homework, error) {
	var h Homework
	err := tx.WithContext(ctx).Where("id = ? AND center_id = ? AND group_id = ?", hwID, centerID, groupID).Take(&h).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("homework: homework: %w", err)
	}
	return &h, nil
}

// StudentUploadedFiles считает загруженные файлы центра, владелец которых — этот ученик.
func (r *Repository) StudentUploadedFiles(ctx context.Context, tx *gorm.DB, centerID, studentID int64, fileIDs []int64) (int64, error) {
	var n int64
	if err := tx.WithContext(ctx).Table("files").Where("id IN ? AND center_id = ? AND student_id = ? AND status = 'uploaded'", fileIDs, centerID, studentID).Count(&n).Error; err != nil {
		return 0, fmt.Errorf("homework: files: %w", err)
	}
	return n, nil
}

// LockHomework сериализует сдачу и проверку одного задания: первая строка сдачи не создаётся дважды.
func (r *Repository) LockHomework(ctx context.Context, tx *gorm.DB, hwID int64) error {
	if err := tx.WithContext(ctx).Exec("SELECT 1 FROM homeworks WHERE id = ? FOR UPDATE", hwID).Error; err != nil {
		return fmt.Errorf("homework: lock: %w", err)
	}
	return nil
}

// InsertCourseCopy вставляет копию домашнего задания курса в группу; повтор того же материала пропускается.
func (r *Repository) InsertCourseCopy(ctx context.Context, tx *gorm.DB, centerID, groupID, courseID, materialID int64, title string, createdBy *int64, now time.Time) error {
	err := tx.WithContext(ctx).Exec(`INSERT INTO homeworks (center_id, group_id, title, mode, source_course_id, source_material_id, created_by_staff_id, created_at)
		VALUES (?, ?, ?, 'teacher_mark', ?, ?, ?, ?)
		ON CONFLICT (group_id, source_course_id, source_material_id) WHERE source_material_id IS NOT NULL DO NOTHING`,
		centerID, groupID, title, courseID, materialID, createdBy, now).Error
	if err != nil {
		return fmt.Errorf("homework: copy from course: %w", err)
	}
	return nil
}

// CenterGradeScale возвращает шкалу оценок центра (5 или 100, BR-057).
func (r *Repository) CenterGradeScale(ctx context.Context, tx *gorm.DB, centerID int64) (int, error) {
	var scale int
	if err := tx.WithContext(ctx).Raw("SELECT grade_scale FROM centers WHERE id = ?", centerID).Scan(&scale).Error; err != nil {
		return 0, fmt.Errorf("homework: grade scale: %w", err)
	}
	return scale, nil
}
