// Демо-аккаунты ученика и родителя для входа по OTP в приложении.

package main

import (
	"context"
	"log/slog"

	"gorm.io/gorm"
)

// seedMobileDemo привязывает одного демо-ученика центра 1 к аккаунту по известному телефону,
// чтобы работал вход по OTP и кабинет ученика в ручном прогоне (мобильный контур ТЗ v2.5).
func seedMobileDemo(ctx context.Context, db *gorm.DB) error {
	const phone = "+992900000001"
	var student struct {
		ID   int64
		Name string
	}
	if err := db.WithContext(ctx).Raw(
		"SELECT id, name FROM students WHERE center_id = 1 AND status = 'active' ORDER BY id LIMIT 1").
		Scan(&student).Error; err != nil {
		return err
	}
	studentID := student.ID
	if studentID == 0 {
		slog.Info("mobile demo skipped (no active student in center 1)")
		return nil
	}
	var accountID int64
	if err := db.WithContext(ctx).Raw(`
		INSERT INTO accounts (phone, display_name, locale, status)
		VALUES (?, ?, 'ru', 'active')
		ON CONFLICT (phone) DO UPDATE SET updated_at = now()
		RETURNING id`, phone, student.Name).Scan(&accountID).Error; err != nil {
		return err
	}
	if err := db.WithContext(ctx).Exec(
		"UPDATE students SET phone = ?, account_id = ?, updated_at = now() WHERE id = ?",
		phone, accountID, studentID).Error; err != nil {
		return err
	}
	if err := db.WithContext(ctx).Exec(`
		INSERT INTO memberships (account_id, tenant_id, role, status, created_by)
		VALUES (?, 1, 'student', 'active', 'seed')
		ON CONFLICT (account_id, tenant_id, role) DO NOTHING`, accountID).Error; err != nil {
		return err
	}
	slog.Info("mobile demo student linked", "phone", phone, "studentId", studentID, "accountId", accountID)

	// Демо-родитель (мать) того же ученика: кабинет родителя.
	const parentPhone = "+992900000002"
	var parentAccID int64
	if err := db.WithContext(ctx).Raw(`
		INSERT INTO accounts (phone, display_name, locale, status)
		VALUES (?, ?, 'ru', 'active')
		ON CONFLICT (phone) DO UPDATE SET updated_at = now()
		RETURNING id`, parentPhone, parentName(student.Name)).Scan(&parentAccID).Error; err != nil {
		return err
	}
	if err := db.WithContext(ctx).Exec(`
		INSERT INTO memberships (account_id, tenant_id, role, status, created_by)
		VALUES (?, 1, 'parent', 'active', 'seed')
		ON CONFLICT (account_id, tenant_id, role) DO NOTHING`, parentAccID).Error; err != nil {
		return err
	}
	if err := db.WithContext(ctx).Exec(`
		INSERT INTO student_guardians (tenant_id, student_id, account_id, relation, status, created_by)
		VALUES (1, ?, ?, 'Родитель', 'active', 'seed')
		ON CONFLICT (student_id, account_id) DO NOTHING`, studentID, parentAccID).Error; err != nil {
		return err
	}
	slog.Info("mobile demo parent linked", "phone", parentPhone, "accountId", parentAccID, "childStudentId", studentID)
	return nil
}
