package profile

import (
	"context"

	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// PhoneChanger — смена телефона с подтверждением кодом (реализует identity.Service).
type PhoneChanger interface {
	RequestPhoneChange(ctx context.Context, actor audit.Actor, accountID int64, newPhone string) error
	ConfirmPhoneChange(ctx context.Context, actor audit.Actor, accountID int64, code string) error
}

// PasswordChanger — смена пароля сотрудника (реализует auth.Service).
type PasswordChanger interface {
	ChangeOwnStaffPassword(ctx context.Context, staffID int64, current, newPassword string) error
}

// Handler — маршруты профиля пользователя и профиля ребёнка.
type Handler struct {
	svc      *Service
	phone    PhoneChanger
	password PasswordChanger
}

// NewHandler создаёт обработчик.
func NewHandler(svc *Service, phone PhoneChanger, password PasswordChanger) *Handler {
	return &Handler{svc: svc, phone: phone, password: password}
}

// Register подключает маршруты. Свой профиль — любой роли со своим аккаунтом (вход по номеру телефона);
// пароль — сотруднику с выданным логином; профиль ребёнка — родителю.
func (h *Handler) Register(r gin.IRouter) {
	r.GET("/me/profile", h.get)
	r.PATCH("/me/profile", h.update)
	r.POST("/me/profile/avatar", h.requestAvatar)
	r.POST("/me/profile/avatar/:fid/confirm", h.confirmAvatar)
	r.DELETE("/me/profile/avatar", h.deleteAvatar)
	r.POST("/me/profile/password", h.changePassword)
	r.POST("/me/profile/phone", h.requestPhone)
	r.POST("/me/profile/phone/confirm", h.confirmPhone)
	p := auth.RequireRole(auth.RoleParent)
	r.GET("/me/children/:sid/profile", p, h.getChild)
	r.PATCH("/me/children/:sid/profile", p, h.updateChild)
	r.POST("/me/children/:sid/photo", p, h.requestChildPhoto)
	r.POST("/me/children/:sid/photo/:fid/confirm", p, h.confirmChildPhoto)
}

// self — владелец профиля из токена: аккаунт; у ученика со своим входом ещё ученик и центр.
type self struct {
	accountID           int64
	studentID, tenantID *int64
}

// accountCtx — аккаунт из токена; без аккаунта (вход по логину и паролю без привязки к номеру) профиля нет.
func accountCtx(c *gin.Context) (self, bool) {
	p, has := auth.Principal(c)
	if !has || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Профиль доступен при входе по номеру телефона"))
		return self{}, false
	}
	out := self{accountID: *p.AccountID}
	if p.Role == auth.RoleStudent {
		out.studentID, out.tenantID = p.StudentID, p.TenantID
	}
	return out, true
}

func (h *Handler) get(c *gin.Context) {
	if p, ok := accountCtx(c); ok {
		res, err := h.svc.Get(c.Request.Context(), p.accountID, p.studentID, p.tenantID)
		httpx.Reply(c, res, err)
	}
}

func (h *Handler) update(c *gin.Context) {
	p, ok := accountCtx(c)
	if !ok {
		return
	}
	var req UpdateProfileRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	if _, err := h.svc.Update(c.Request.Context(), p.accountID, req); err != nil {
		httpx.Fail(c, err)
		return
	}
	res, err := h.svc.Get(c.Request.Context(), p.accountID, p.studentID, p.tenantID)
	httpx.Reply(c, res, err)
}

func (h *Handler) requestAvatar(c *gin.Context) {
	p, ok := accountCtx(c)
	if !ok {
		return
	}
	var req UploadRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.RequestAvatar(c.Request.Context(), p.accountID, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) confirmAvatar(c *gin.Context) {
	p, ok := accountCtx(c)
	if !ok {
		return
	}
	fid, ok := httpx.IDParam(c, "fid")
	if !ok {
		return
	}
	res, err := h.svc.ConfirmAvatar(c.Request.Context(), p.accountID, fid)
	httpx.Reply(c, res, err)
}

func (h *Handler) deleteAvatar(c *gin.Context) {
	if p, ok := accountCtx(c); ok {
		res, err := h.svc.DeleteAvatar(c.Request.Context(), p.accountID)
		httpx.Reply(c, res, err)
	}
}

func (h *Handler) changePassword(c *gin.Context) {
	var req ChangePasswordRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	p, has := auth.Principal(c)
	if !has || p.StaffID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeConflict, "Вход по SMS-коду: пароля нет"))
		return
	}
	err := h.password.ChangeOwnStaffPassword(c.Request.Context(), *p.StaffID, req.CurrentPassword, req.NewPassword)
	httpx.Reply(c, gin.H{"ok": true}, err)
}

func (h *Handler) requestPhone(c *gin.Context) {
	p, ok := accountCtx(c)
	if !ok {
		return
	}
	var req ChangePhoneRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	err := h.phone.RequestPhoneChange(c.Request.Context(), auth.ActorFrom(c), p.accountID, req.NewPhone)
	httpx.Reply(c, gin.H{"sent": true}, err)
}

func (h *Handler) confirmPhone(c *gin.Context) {
	p, ok := accountCtx(c)
	if !ok {
		return
	}
	var req ConfirmPhoneRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	if err := h.phone.ConfirmPhoneChange(c.Request.Context(), auth.ActorFrom(c), p.accountID, req.Code); err != nil {
		httpx.Fail(c, err)
		return
	}
	res, err := h.svc.Get(c.Request.Context(), p.accountID, p.studentID, p.tenantID)
	httpx.Reply(c, res, err)
}

func (h *Handler) childCtx(c *gin.Context) (int64, int64, bool) {
	p, ok := accountCtx(c)
	if !ok {
		return 0, 0, false
	}
	sid, ok := httpx.IDParam(c, "sid")
	return p.accountID, sid, ok
}

func (h *Handler) getChild(c *gin.Context) {
	if acc, sid, ok := h.childCtx(c); ok {
		res, err := h.svc.GetChild(c.Request.Context(), acc, sid)
		httpx.Reply(c, res, err)
	}
}

func (h *Handler) updateChild(c *gin.Context) {
	acc, sid, ok := h.childCtx(c)
	if !ok {
		return
	}
	var req UpdateChildRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.UpdateChild(c.Request.Context(), acc, sid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) requestChildPhoto(c *gin.Context) {
	acc, sid, ok := h.childCtx(c)
	if !ok {
		return
	}
	var req UploadRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.RequestChildPhoto(c.Request.Context(), acc, sid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) confirmChildPhoto(c *gin.Context) {
	acc, sid, ok := h.childCtx(c)
	if !ok {
		return
	}
	fid, ok := httpx.IDParam(c, "fid")
	if !ok {
		return
	}
	res, err := h.svc.ConfirmChildPhoto(c.Request.Context(), acc, sid, fid)
	httpx.Reply(c, res, err)
}
