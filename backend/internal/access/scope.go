// Package access — ограничение данных кабинета центра филиалом сотрудника (BR-038).
// Scope строит только middleware CenterScope; сервисы читают его из контекста запроса.
package access

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"github.com/line/eduhub-backend/internal/audit"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
	"gorm.io/gorm"
)

// Scope — область данных запроса: центр, рабочая роль и (для admin/cashier) филиал.
type Scope struct {
	CenterID int64
	Role     string
	BranchID *int64
	// AccountID — аккаунт сотрудника (admin/cashier); nil у веб-владельца и SuperAdmin.
	AccountID *int64
}

// Restricted сообщает, что доступ ограничен одним филиалом (администратор, кассир).
func (s Scope) Restricted() bool {
	return s.Role == auth.RoleAdmin || s.Role == auth.RoleCashier
}

// AllowsBranch — допустим ли объект филиала b. Ограниченная роль без филиала или объект без филиала
// не проходят (fail closed).
func (s Scope) AllowsBranch(b *int64) bool {
	if !s.Restricted() {
		return true
	}
	return s.BranchID != nil && b != nil && *s.BranchID == *b
}

type ctxKey struct{}

// With кладёт scope в контекст.
func With(ctx context.Context, s Scope) context.Context { return context.WithValue(ctx, ctxKey{}, s) }

// From читает scope из контекста; ok=false — вызов не из HTTP-запроса кабинета (воркер, внутренние вызовы).
func From(ctx context.Context) (Scope, bool) {
	s, ok := ctx.Value(ctxKey{}).(Scope)
	return s, ok
}

// BranchFilter возвращает филиал для фильтра выборок: nil — без ограничения. Для ограниченной роли
// без филиала возвращает -1 (несуществующий филиал, пустая выборка).
func BranchFilter(ctx context.Context) *int64 {
	s, ok := From(ctx)
	if !ok || !s.Restricted() {
		return nil
	}
	if s.BranchID == nil {
		none := int64(-1)
		return &none
	}
	b := *s.BranchID
	return &b
}

// ErrNotFound — объект чужого филиала неотличим от несуществующего.
func ErrNotFound(what string) error { return apierr.NotFound(what) }

// Resolve строит scope по токену: admin/cashier — одним запросом по членству; прочие роли — весь центр.
func Resolve(ctx context.Context, db *gorm.DB, p *auth.Claims, centerID int64) (Scope, error) {
	forbidden := apierr.New(apierr.CodeForbidden, "Нет доступа к этому центру")
	if p == nil {
		return Scope{}, apierr.New(apierr.CodeUnauthorized, "Требуется авторизация")
	}
	if p.Role == auth.RoleSuperAdmin {
		return Scope{CenterID: centerID, Role: p.Role}, nil
	}
	if !auth.IsCenterStaffRole(p.Role) || p.TenantID == nil || *p.TenantID != centerID {
		return Scope{}, forbidden
	}
	if p.Role != auth.RoleAdmin && p.Role != auth.RoleCashier {
		return Scope{CenterID: centerID, Role: p.Role}, nil
	}
	if p.AccountID == nil {
		return Scope{}, forbidden
	}
	var branch *int64
	err := db.WithContext(ctx).Raw(`SELECT m.branch_id FROM memberships m
		JOIN branches b ON b.id = m.branch_id AND b.center_id = m.tenant_id
		WHERE m.account_id = ? AND m.tenant_id = ? AND m.role = ? AND m.status = 'active'`,
		*p.AccountID, centerID, p.Role).Row().Scan(&branch)
	if errors.Is(err, sql.ErrNoRows) {
		return Scope{}, forbidden
	}
	if err != nil {
		return Scope{}, fmt.Errorf("access: загрузка членства: %w", err)
	}
	if branch == nil {
		return Scope{}, forbidden
	}
	return Scope{CenterID: centerID, Role: p.Role, BranchID: branch, AccountID: p.AccountID}, nil
}

// CenterScope — middleware для маршрутов /centers/:id/...: строит Scope и кладёт в контекст запроса.
// Нет филиала, членство отозвано, центр не совпадает — 403.
func CenterScope(db *gorm.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		if !strings.HasPrefix(c.FullPath(), "/centers/:id") {
			c.Next()
			return
		}
		id, err := strconv.ParseInt(c.Param("id"), 10, 64)
		if err != nil {
			c.Next()
			return
		}
		// Записи аудита запроса к центру относятся к этому центру (журнал центра, BR-060).
		c.Request = c.Request.WithContext(audit.WithCenter(c.Request.Context(), id))
		p, ok := auth.Principal(c)
		if !ok || !auth.IsCenterStaffRole(p.Role) {
			c.Next() // авторизацию и роль проверяют RequireRole маршрута
			return
		}
		s, err := Resolve(c.Request.Context(), db, p, id)
		if err != nil {
			httpx.Fail(c, err)
			c.Abort()
			return
		}
		c.Request = c.Request.WithContext(With(c.Request.Context(), s))
		c.Next()
	}
}
