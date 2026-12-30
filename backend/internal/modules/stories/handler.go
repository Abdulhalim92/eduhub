package stories

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — маршруты историй урока: преподаватель пишет, ученик и родитель читают и реагируют.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик историй.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты. Кабинета центра и платформы здесь нет: истории видят только участники
// группы (LRN-TCH-060, Q-048).
func (h *Handler) Register(r gin.IRouter) {
	t := auth.RequireRole(auth.RoleTeacher)
	r.GET("/me/teacher/lessons/:id/story", t, h.teacherGet)
	r.PUT("/me/teacher/lessons/:id/story", t, h.teacherPut)
	r.GET("/me/stories", auth.RequireRole(auth.RoleStudent), h.studentList)
	r.GET("/me/children/:sid/stories", auth.RequireRole(auth.RoleParent), h.childList)
	both := auth.RequireRole(auth.RoleStudent, auth.RoleParent)
	r.PUT("/me/stories/:sid/reaction", both, h.react)
	r.DELETE("/me/stories/:sid/reaction", both, h.unreact)
}

func (h *Handler) teacherGet(c *gin.Context) {
	cid, sid, ok := teacherCtx(c)
	if !ok {
		return
	}
	lid, ok := httpx.IDParam(c, "id")
	if !ok {
		return
	}
	res, err := h.svc.TeacherStory(c.Request.Context(), cid, sid, lid)
	httpx.Reply(c, res, err)
}

func (h *Handler) teacherPut(c *gin.Context) {
	cid, sid, ok := teacherCtx(c)
	if !ok {
		return
	}
	lid, ok := httpx.IDParam(c, "id")
	if !ok {
		return
	}
	var req PutStoryRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.PutStory(c.Request.Context(), cid, sid, lid, req.Text)
	httpx.Reply(c, res, err)
}

func (h *Handler) studentList(c *gin.Context) {
	v, ok := viewerCtx(c)
	if !ok {
		return
	}
	res, err := h.svc.List(c.Request.Context(), v.tenantID, v.studentID, v.accountID, httpx.ParsePage(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) childList(c *gin.Context) {
	v, ok := viewerCtx(c)
	if !ok {
		return
	}
	sid, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.ListForChild(c.Request.Context(), v.accountID, sid, httpx.ParsePage(c))
	httpx.Reply(c, res, err)
}

func (h *Handler) react(c *gin.Context) {
	v, ok := viewerCtx(c)
	if !ok {
		return
	}
	id, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	var req ReactionRequest
	if !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.React(c.Request.Context(), v.role, v.accountID, v.tenantID, v.studentID, id, req.Reaction)
	httpx.Reply(c, res, err)
}

func (h *Handler) unreact(c *gin.Context) {
	v, ok := viewerCtx(c)
	if !ok {
		return
	}
	id, ok := httpx.IDParam(c, "sid")
	if !ok {
		return
	}
	res, err := h.svc.Unreact(c.Request.Context(), v.role, v.accountID, v.tenantID, v.studentID, id)
	httpx.Reply(c, res, err)
}

func teacherCtx(c *gin.Context) (centerID, staffID int64, ok bool) {
	p, has := auth.Principal(c)
	if !has || p.TenantID == nil || p.StaffID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Нужен вход преподавателя в центре"))
		return 0, 0, false
	}
	return *p.TenantID, *p.StaffID, true
}

// viewer — кто читает ленту: ученик со своим входом (центр и ученик из токена) или родитель.
type viewer struct {
	role                           string
	accountID, tenantID, studentID int64
}

func viewerCtx(c *gin.Context) (viewer, bool) {
	p, has := auth.Principal(c)
	if !has || p.AccountID == nil {
		httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Нужен вход ученика или родителя"))
		return viewer{}, false
	}
	if p.Role == auth.RoleStudent {
		if p.StudentID == nil || p.TenantID == nil {
			httpx.Fail(c, apierr.New(apierr.CodeForbidden, "Нужен вход ученика"))
			return viewer{}, false
		}
		return viewer{role: auth.RoleStudent, accountID: *p.AccountID, tenantID: *p.TenantID, studentID: *p.StudentID}, true
	}
	return viewer{role: auth.RoleParent, accountID: *p.AccountID}, true
}
