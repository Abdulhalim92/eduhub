package schedule

import (
	"github.com/gin-gonic/gin"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Handler — аудитории и исключения расписания в кабинете центра.
type Handler struct{ svc *Service }

// NewHandler создаёт обработчик.
func NewHandler(svc *Service) *Handler { return &Handler{svc: svc} }

// Register подключает маршруты: владелец и администратор филиала (в пределах своего филиала, BR-038).
func (h *Handler) Register(r gin.IRouter) {
	ownerAdmin := auth.RequireRole(auth.RoleSuperAdmin, auth.RoleCenterAdmin, auth.RoleOwner, auth.RoleAdmin)
	r.GET("/centers/:id/rooms", ownerAdmin, h.rooms)
	r.POST("/centers/:id/rooms", ownerAdmin, h.createRoom)
	r.PATCH("/centers/:id/rooms/:rid", ownerAdmin, h.updateRoom)
	r.GET("/centers/:id/schedule/exceptions", ownerAdmin, h.exceptions)
	r.POST("/centers/:id/schedule/exceptions", ownerAdmin, h.createException)
	r.DELETE("/centers/:id/schedule/exceptions/:eid", ownerAdmin, h.deleteException)
}

func (h *Handler) rooms(c *gin.Context) {
	if id, ok := auth.CenterParam(c); ok {
		res, err := h.svc.Rooms(c.Request.Context(), id)
		httpx.Reply(c, gin.H{"items": res}, err)
	}
}

func (h *Handler) createRoom(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	var req RoomRequest
	if !ok || !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateRoom(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) updateRoom(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	rid, ok := httpx.IDParam(c, "rid")
	var req UpdateRoomRequest
	if !ok || !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.UpdateRoom(c.Request.Context(), auth.ActorFrom(c), id, rid, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) exceptions(c *gin.Context) {
	if id, ok := auth.CenterParam(c); ok {
		res, err := h.svc.Exceptions(c.Request.Context(), id, c.Query("from"), c.Query("to"))
		httpx.Reply(c, gin.H{"items": res}, err)
	}
}

func (h *Handler) createException(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	var req ExceptionRequest
	if !ok || !httpx.BindJSON(c, &req) {
		return
	}
	res, err := h.svc.CreateException(c.Request.Context(), auth.ActorFrom(c), id, req)
	httpx.Reply(c, res, err)
}

func (h *Handler) deleteException(c *gin.Context) {
	id, ok := auth.CenterParam(c)
	if !ok {
		return
	}
	eid, ok := httpx.IDParam(c, "eid")
	if !ok {
		return
	}
	httpx.Reply(c, gin.H{"deleted": true}, h.svc.DeleteException(c.Request.Context(), auth.ActorFrom(c), id, eid))
}
