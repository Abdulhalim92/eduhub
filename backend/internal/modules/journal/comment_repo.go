package journal

import (
	"context"
	"errors"
	"fmt"

	"gorm.io/gorm"
)

// noticeInfo — группа занятия для текста уведомления и выбора администраторов филиала.
type noticeInfo struct {
	GroupName string `gorm:"column:name"`
	BranchID  *int64 `gorm:"column:branch_id"`
}

// FindAttendance возвращает прежнюю отметку ученика на занятии; nil — отметки ещё нет.
func (r *Repository) FindAttendance(ctx context.Context, tx *gorm.DB, lessonID, studentID int64) (*Attendance, error) {
	var a Attendance
	err := tx.WithContext(ctx).Where("lesson_id = ? AND student_id = ?", lessonID, studentID).Take(&a).Error
	if errors.Is(err, gorm.ErrRecordNotFound) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("journal: find attendance: %w", err)
	}
	return &a, nil
}

// LessonNoticeInfo — название и филиал группы занятия.
func (r *Repository) LessonNoticeInfo(ctx context.Context, centerID, groupID int64) (noticeInfo, error) {
	var out noticeInfo
	err := r.db.WithContext(ctx).Table("groups").Select("name, branch_id").
		Where("id = ? AND center_id = ?", groupID, centerID).Take(&out).Error
	if err != nil {
		return noticeInfo{}, fmt.Errorf("journal: notice group: %w", err)
	}
	return out, nil
}

// StudentName — имя ученика центра для текста уведомления.
func (r *Repository) StudentName(ctx context.Context, centerID, studentID int64) (string, error) {
	var name string
	err := r.db.WithContext(ctx).Table("students").Select("name").
		Where("id = ? AND center_id = ?", studentID, centerID).Take(&name).Error
	if err != nil {
		return "", fmt.Errorf("journal: student name: %w", err)
	}
	return name, nil
}

// GuardianAccounts — аккаунты активных родителей ученика в центре (BR-063).
func (r *Repository) GuardianAccounts(ctx context.Context, centerID, studentID int64) ([]int64, error) {
	var ids []int64
	err := r.db.WithContext(ctx).Table("student_guardians").
		Where("tenant_id = ? AND student_id = ? AND status = 'active'", centerID, studentID).
		Order("account_id").Distinct().Pluck("account_id", &ids).Error
	if err != nil {
		return nil, fmt.Errorf("journal: guardian accounts: %w", err)
	}
	return ids, nil
}

// CenterSignalAccounts — получатели сигнала о замечании: активные владельцы и администраторы филиала группы;
// администратор без филиала получает сигналы всех филиалов (BR-038, BR-063).
func (r *Repository) CenterSignalAccounts(ctx context.Context, centerID int64, branchID *int64) ([]int64, error) {
	q := r.db.WithContext(ctx).Table("memberships").
		Where("tenant_id = ? AND status = 'active'", centerID)
	if branchID != nil {
		q = q.Where("(role = 'owner' OR (role = 'admin' AND (branch_id IS NULL OR branch_id = ?)))", *branchID)
	} else {
		q = q.Where("(role = 'owner' OR (role = 'admin' AND branch_id IS NULL))")
	}
	var ids []int64
	if err := q.Order("account_id").Distinct().Pluck("account_id", &ids).Error; err != nil {
		return nil, fmt.Errorf("journal: center signal accounts: %w", err)
	}
	return ids, nil
}
