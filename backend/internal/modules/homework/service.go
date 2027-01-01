package homework

import (
	"context"
	"strconv"
	"strings"
	"time"

	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// Service — домашние задания.
// Guardians — проверка опеки (реализует identity.Repository): центр ребёнка при активной опеке аккаунта.
type Guardians interface {
	ChildCenter(ctx context.Context, accountID, studentID int64) (int64, bool, error)
}

// FileLinks — ссылки на файлы центра (реализует files.Service).
type FileLinks interface {
	DownloadURL(ctx context.Context, centerID, fileID int64) (string, error)
}

type Service struct {
	repo      *Repository
	guardians Guardians
	files     FileLinks
	clock     func() time.Time
}

// NewService создаёт сервис домашних заданий.
func NewService(repo *Repository, guardians Guardians, files FileLinks) *Service {
	return &Service{repo: repo, guardians: guardians, files: files, clock: func() time.Time { return time.Now().UTC() }}
}

// SetClock подменяет источник времени (тесты срока сдачи).
func (s *Service) SetClock(now func() time.Time) { s.clock = now }

// teacherGroup — группа центра, преподаватель которой staffID; иначе 404.
func (s *Service) teacherGroup(ctx context.Context, tx *gorm.DB, centerID, staffID, groupID int64) error {
	ok, err := s.repo.TeacherGroupExists(ctx, tx, centerID, staffID, groupID)
	if err != nil {
		return err
	}
	if !ok {
		return apierr.NotFound("Группа не найдена")
	}
	return nil
}

// teacherHomework — задание группы преподавателя; иначе 404.
func (s *Service) teacherHomework(ctx context.Context, tx *gorm.DB, centerID, staffID, hwID int64) (*Homework, error) {
	h, err := s.repo.TeacherHomework(ctx, tx, centerID, staffID, hwID)
	if err != nil {
		return nil, err
	}
	if h == nil {
		return nil, apierr.NotFound("Задание не найдено")
	}
	return h, nil
}

// Create создаёт задание в группе преподавателя (BR-047): режим обязателен, у онлайн-сдачи — срок.
func (s *Service) Create(ctx context.Context, centerID, staffID, groupID int64, req CreateRequest) (HomeworkDTO, error) {
	title := strings.TrimSpace(req.Title)
	fields := map[string]string{}
	if n := len([]rune(title)); n < 2 || n > 200 {
		fields["title"] = "Название — от 2 до 200 символов"
	}
	if len([]rune(req.Body)) > 4000 {
		fields["body"] = "Описание — не длиннее 4000 символов"
	}
	switch req.Mode {
	case ModeOnline:
		if req.Deadline == nil {
			fields["deadline"] = "Для онлайн-сдачи укажите срок сдачи"
		}
	case ModeTeacherMark:
	default:
		fields["mode"] = "Выберите режим: онлайн-сдача или отметка преподавателя"
	}
	if len(fields) > 0 {
		return HomeworkDTO{}, apierr.Validation("Проверьте данные задания", fields)
	}
	h := Homework{CenterID: centerID, GroupID: groupID, LessonID: req.LessonID, Title: title, Body: strings.TrimSpace(req.Body),
		Mode: req.Mode, Deadline: req.Deadline, AcceptLate: req.AcceptLate == nil || *req.AcceptLate,
		CreatedByStaffID: &staffID, CreatedAt: s.clock()}
	if req.Mode == ModeTeacherMark {
		h.Deadline = nil // срок — только для онлайн-сдачи
	}
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := s.teacherGroup(ctx, tx, centerID, staffID, groupID); err != nil {
			return err
		}
		if req.LessonID != nil {
			if ok, err := s.repo.LessonInGroup(ctx, tx, *req.LessonID, groupID); err != nil {
				return err
			} else if !ok {
				return apierr.Field("Занятие не из этой группы", "lessonId", "Выберите занятие группы")
			}
		}
		return s.repo.Create(ctx, tx, &h)
	})
	if err != nil {
		return HomeworkDTO{}, err
	}
	return homeworkToDTO(h), nil
}

// ListGroup — задания группы преподавателя, новые первыми.
func (s *Service) ListGroup(ctx context.Context, centerID, staffID, groupID int64, p httpx.Page) (HomeworkListResponse, error) {
	if err := s.teacherGroup(ctx, s.repo.DB(), centerID, staffID, groupID); err != nil {
		return HomeworkListResponse{}, err
	}
	rows, total, err := s.repo.GroupHomeworks(ctx, centerID, groupID, p)
	if err != nil {
		return HomeworkListResponse{}, err
	}
	out := HomeworkListResponse{Items: make([]HomeworkDTO, 0, len(rows)), Total: total, Page: p.Page, PageSize: p.PageSize}
	for _, h := range rows {
		out.Items = append(out.Items, homeworkToDTO(h))
	}
	return out, nil
}

// Submissions — очередь проверки: все ученики группы со статусом сдачи.
func (s *Service) Submissions(ctx context.Context, centerID, staffID, hwID int64) ([]SubmissionDTO, error) {
	h, err := s.teacherHomework(ctx, s.repo.DB(), centerID, staffID, hwID)
	if err != nil {
		return nil, err
	}
	students, err := s.repo.GroupStudents(ctx, centerID, h.GroupID)
	if err != nil {
		return nil, err
	}
	subs, err := s.repo.HomeworkSubmissions(ctx, h.ID)
	if err != nil {
		return nil, err
	}
	byStudent := map[int64]*Submission{}
	for i := range subs {
		byStudent[subs[i].StudentID] = &subs[i]
	}
	out := make([]SubmissionDTO, 0, len(students))
	for _, st := range students {
		out = append(out, submissionToDTO(st.ID, st.Name, byStudent[st.ID]))
	}
	return out, nil
}

// Review — проверка работы (BR-047): онлайн-сдача — оценка в пределах шкалы после сдачи; отметка
// преподавателя — «Сдал/Не сдал» без оценки. Ученик должен быть из группы задания.
func (s *Service) Review(ctx context.Context, centerID, staffID, hwID, studentID int64, req ReviewRequest) (SubmissionDTO, error) {
	var out SubmissionDTO
	err := s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		h, err := s.teacherHomework(ctx, tx, centerID, staffID, hwID)
		if err != nil {
			return err
		}
		if err := s.repo.LockHomework(ctx, tx, h.ID); err != nil {
			return err
		}
		if ok, err := s.repo.StudentInGroup(ctx, tx, centerID, h.GroupID, studentID); err != nil {
			return err
		} else if !ok {
			return apierr.NotFound("Ученик не найден в группе")
		}
		sub, err := s.repo.SubmissionForUpdate(ctx, tx, h.ID, studentID)
		if err != nil {
			return err
		}
		found := sub != nil
		if !found {
			sub = &Submission{HomeworkID: h.ID, StudentID: studentID}
		}
		now := s.clock()
		switch h.Mode {
		case ModeOnline:
			if req.Passed != nil {
				return apierr.Field("Для онлайн-сдачи ставится оценка, а не «Сдал/Не сдал»", "passed", "Только для отметки преподавателя")
			}
			scale, err := s.repo.CenterGradeScale(ctx, tx, centerID)
			if err != nil {
				return err
			}
			if req.Grade == nil || *req.Grade < gradeMin || *req.Grade > scale {
				return apierr.Field("Оценка — от 0 до "+strconv.Itoa(scale), "grade", "0.."+strconv.Itoa(scale))
			}
			if !found {
				return apierr.Conflict("Работа ещё не сдана")
			}
			sub.Status, sub.Grade, sub.GradeScale = StatusReviewed, req.Grade, &scale
		default:
			if req.Grade != nil {
				return apierr.Field("Для отметки преподавателя оценка не ставится", "grade", "Только «Сдал/Не сдал»")
			}
			if req.Passed == nil {
				return apierr.Field("Отметьте «Сдал» или «Не сдал»", "passed", "true или false")
			}
			sub.Status, sub.Passed = StatusMarked, req.Passed
		}
		sub.Comment = strings.TrimSpace(req.Comment)
		sub.ReviewedByStaffID, sub.ReviewedAt = &staffID, &now
		if err := s.repo.SaveSubmission(ctx, tx, sub); err != nil {
			return err
		}
		out = submissionToDTO(studentID, "", sub)
		return nil
	})
	return out, err
}

// studentGroup — группа ученика (students.group_id); nil — ученик без группы; нет ученика — 404.
func (s *Service) studentGroup(ctx context.Context, tenantID, studentID int64) (*int64, error) {
	gid, found, err := s.repo.StudentGroup(ctx, tenantID, studentID)
	if err != nil {
		return nil, err
	}
	if !found {
		return nil, apierr.NotFound("Ученик не найден")
	}
	return gid, nil
}

// StudentList — задания группы ученика с его сдачами. show — группа по его сдаче (all или пусто — все, todo,
// review, done; иное — VALIDATION fields.show); порядок и счётчики фильтра считает сервер (BR-047).
func (s *Service) StudentList(ctx context.Context, tenantID, studentID int64, p httpx.Page, show string) (HomeworkListResponse, error) {
	if show == "" {
		show = ShowAll
	}
	if show != ShowAll && show != ShowTodo && show != ShowReview && show != ShowDone {
		return HomeworkListResponse{}, apierr.Field("Неизвестный фильтр заданий", "show", "all, todo, review или done")
	}
	gid, err := s.studentGroup(ctx, tenantID, studentID)
	if err != nil {
		return HomeworkListResponse{}, err
	}
	out := HomeworkListResponse{Items: []HomeworkDTO{}, Page: p.Page, PageSize: p.PageSize, Counts: &HomeworkCounts{}}
	if gid == nil {
		return out, nil
	}
	counts, err := s.repo.StudentCounts(ctx, tenantID, *gid, studentID)
	if err != nil {
		return HomeworkListResponse{}, err
	}
	out.Counts = &counts
	rows, total, err := s.repo.StudentHomeworks(ctx, tenantID, *gid, studentID, show, p)
	if err != nil {
		return HomeworkListResponse{}, err
	}
	ids := make([]int64, 0, len(rows))
	for _, h := range rows {
		ids = append(ids, h.ID)
	}
	subs, err := s.repo.StudentSubmissions(ctx, studentID, ids)
	if err != nil {
		return HomeworkListResponse{}, err
	}
	byHW := map[int64]*Submission{}
	for i := range subs {
		byHW[subs[i].HomeworkID] = &subs[i]
	}
	out.Total = total
	for _, h := range rows {
		d := homeworkToDTO(h)
		my := submissionToDTO(studentID, "", byHW[h.ID])
		d.My = &my
		out.Items = append(out.Items, d)
	}
	return out, nil
}

// Submit — онлайн-сдача (BR-047): до срока — «Сдано», после — «Сдано после срока»; до проверки можно сдать
// заново (учитывается последняя); проверенная работа не пересдаётся.
func (s *Service) Submit(ctx context.Context, tenantID, studentID, hwID int64, req SubmitRequest) (SubmissionDTO, error) {
	text := strings.TrimSpace(req.Text)
	fileIDs, err := uniqueFileIDs(req.FileIDs)
	if err != nil {
		return SubmissionDTO{}, err
	}
	if text == "" && len(fileIDs) == 0 {
		return SubmissionDTO{}, apierr.Field("Добавьте ответ: текст или файл", "text", "Текст ответа или файл")
	}
	if len([]rune(text)) > 8000 {
		return SubmissionDTO{}, apierr.Field("Ответ — не длиннее 8000 символов", "text", "До 8000 символов")
	}
	var out SubmissionDTO
	err = s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		gid, err := s.studentGroup(ctx, tenantID, studentID)
		if err != nil {
			return err
		}
		if gid == nil {
			return apierr.NotFound("Задание не найдено")
		}
		h, err := s.repo.GroupHomework(ctx, tx, tenantID, *gid, hwID)
		if err != nil {
			return err
		}
		if h == nil {
			return apierr.NotFound("Задание не найдено")
		}
		if h.Mode != ModeOnline {
			return apierr.Conflict("Это задание сдаётся преподавателю вживую")
		}
		if err := s.repo.LockHomework(ctx, tx, h.ID); err != nil {
			return err
		}
		if len(fileIDs) > 0 {
			n, err := s.repo.StudentUploadedFiles(ctx, tx, tenantID, studentID, fileIDs)
			if err != nil {
				return err
			}
			if n != int64(len(fileIDs)) {
				return apierr.Field("Файл не найден", "fileIds", "Приложите свои загруженные файлы")
			}
		}
		sub, err := s.repo.SubmissionForUpdate(ctx, tx, h.ID, studentID)
		if err != nil {
			return err
		}
		if sub == nil {
			sub = &Submission{HomeworkID: h.ID, StudentID: studentID}
		}
		if sub.Status == StatusReviewed {
			return apierr.Conflict("Работа уже проверена — пересдать нельзя")
		}
		now := s.clock()
		sub.Status = StatusSubmitted
		if h.Deadline != nil && now.After(*h.Deadline) {
			if !h.AcceptLate {
				return apierr.Conflict("Срок сдачи прошёл: задание после срока не принимается")
			}
			sub.Status = StatusLate
		}
		sub.Text, sub.SubmittedAt = text, &now
		if err := s.repo.SaveSubmission(ctx, tx, sub); err != nil {
			return err
		}
		if err := s.repo.ReplaceSubmissionFiles(ctx, tx, sub.ID, fileIDs); err != nil {
			return err
		}
		sub.FileIDs = fileIDs
		out = submissionToDTO(studentID, "", sub)
		return nil
	})
	return out, err
}

// ChildList — задания, статусы, оценки и комментарии ребёнка для родителя с активной опекой; чужой ребёнок — 404.
func (s *Service) ChildList(ctx context.Context, accountID, studentID int64, p httpx.Page, show string) (HomeworkListResponse, error) {
	tenant, found, err := s.guardians.ChildCenter(ctx, accountID, studentID)
	if err != nil {
		return HomeworkListResponse{}, err
	}
	if !found {
		return HomeworkListResponse{}, apierr.NotFound("Ребёнок не найден")
	}
	return s.StudentList(ctx, tenant, studentID, p, show)
}

// StudentFileURL выдаёт ученику ссылку на файл своей сдачи (BR-058): задание его группы, файл — из его сдачи этого
// задания; иначе NOT_FOUND. Ссылка временная, как у преподавателя.
func (s *Service) StudentFileURL(ctx context.Context, tenantID, studentID, hwID, fileID int64) (string, error) {
	gid, err := s.studentGroup(ctx, tenantID, studentID)
	if err != nil {
		return "", err
	}
	if gid == nil {
		return "", apierr.NotFound("Задание не найдено")
	}
	h, err := s.repo.GroupHomework(ctx, s.repo.DB(), tenantID, *gid, hwID)
	if err != nil {
		return "", err
	}
	if h == nil {
		return "", apierr.NotFound("Задание не найдено")
	}
	ok, err := s.repo.StudentHasFile(ctx, hwID, studentID, fileID)
	if err != nil {
		return "", err
	}
	if !ok {
		return "", apierr.NotFound("Файл не найден")
	}
	return s.files.DownloadURL(ctx, tenantID, fileID)
}

// CopyCourseHomework копирует домашние задания курса в группу в транзакции прикрепления курса (BR-042).
// Копия — задание с отметкой преподавателя: режим «онлайн-сдача» требует срока, который задаёт преподаватель
// при создании своего задания. Повторное копирование того же материала пропускается.
func (s *Service) CopyCourseHomework(ctx context.Context, tx *gorm.DB, centerID, groupID, courseID int64, createdBy *int64, materialIDs []int64, titles []string) error {
	now := s.clock()
	for i, mid := range materialIDs {
		title := strings.TrimSpace(titles[i])
		if n := len([]rune(title)); n < 2 {
			title = "Домашнее задание"
		} else if n > 200 {
			title = string([]rune(title)[:200])
		}
		if err := s.repo.InsertCourseCopy(ctx, tx, centerID, groupID, courseID, mid, title, createdBy, now); err != nil {
			return err
		}
	}
	return nil
}

// uniqueFileIDs проверяет набор файлов сдачи: без повторов, не больше maxSubmissionFiles (BR-047).
func uniqueFileIDs(ids []int64) ([]int64, error) {
	out := make([]int64, 0, len(ids))
	seen := map[int64]bool{}
	for _, id := range ids {
		if seen[id] {
			continue
		}
		seen[id] = true
		out = append(out, id)
	}
	if len(out) > maxSubmissionFiles {
		return nil, apierr.Field("Можно приложить не больше 3 файлов", "fileIds", "До 3 файлов")
	}
	return out, nil
}

// TeacherFileURL выдаёт преподавателю группы ссылку на файл сдачи его задания; файл не из сдач — NOT_FOUND.
func (s *Service) TeacherFileURL(ctx context.Context, centerID, staffID, hwID, fileID int64) (string, error) {
	h, err := s.repo.TeacherHomework(ctx, s.repo.DB(), centerID, staffID, hwID)
	if err != nil {
		return "", err
	}
	if h == nil {
		return "", apierr.NotFound("Задание не найдено")
	}
	ok, err := s.repo.HomeworkHasFile(ctx, hwID, fileID)
	if err != nil {
		return "", err
	}
	if !ok {
		return "", apierr.NotFound("Файл не найден")
	}
	return s.files.DownloadURL(ctx, centerID, fileID)
}
