// Учётные записи суперадмина платформы и администратора демо-центра.

package main

import (
	"context"
	"log/slog"

	"github.com/line/eduhub-backend/internal/auth"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func seedSuperAdmin(ctx context.Context, db *gorm.DB, bcryptCost int) error {
	login := envDefault("SEED_ADMIN_LOGIN", "admin")
	password := envDefault("SEED_ADMIN_PASSWORD", "admin12345")
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcryptCost)
	if err != nil {
		return err
	}
	u := auth.User{
		Login:              login,
		PasswordHash:       string(hash),
		Role:               auth.RoleSuperAdmin,
		Name:               "Алексей К.",
		MustChangePassword: true,
		Active:             true,
	}
	res := db.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(&u)
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected > 0 {
		slog.Info("superadmin created", "login", login, "password", password)
	} else {
		slog.Info("superadmin already exists", "login", login)
	}
	return nil
}

// seedCenterAdmin создаёт администратора центра 1 (дев-доступ к кабинетным эндпоинтам).
func seedCenterAdmin(ctx context.Context, db *gorm.DB, bcryptCost int) error {
	login := envDefault("SEED_CENTER_ADMIN_LOGIN", "center1")
	password := envDefault("SEED_CENTER_ADMIN_PASSWORD", "center12345")
	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcryptCost)
	if err != nil {
		return err
	}
	tenant := int64(1)
	u := auth.User{
		Login: login, PasswordHash: string(hash), Role: auth.RoleCenterAdmin, Name: "Анна Смирнова",
		TenantID: &tenant, MustChangePassword: true, Active: true,
	}
	res := db.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(&u)
	if res.Error != nil {
		return res.Error
	}
	if res.RowsAffected > 0 {
		slog.Info("center admin created", "login", login, "password", password, "centerId", tenant)
	}
	return nil
}
