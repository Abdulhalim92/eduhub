// Package journal — электронный журнал (LRN-TCH): занятия, посещаемость, смены преподавателей,
// бонусные баллы и тесты с автопроверкой. Область спроектирована от спеки (в прототипе отсутствует).
package journal

import (
	"context"
	"strconv"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// ConductHook вызывается при переводе занятия в «Проведён» в той же транзакции: списание
// оплаченных уроков у присутствовавших и начисление зарплаты. Реализуется модулем cashier и
// внедряется через SetConductHook — journal не импортирует cashier (нет цикла). nil — без побочек.
type ConductHook interface {
	OnConducted(ctx context.Context, tx *gorm.DB, lesson Lesson, presentStudentIDs []int64) error
}

// PointsGranter начисляет баллы лотом в переданной транзакции (реализует cashier.Service, CTR-FIN-030).
type PointsGranter interface {
	GrantPoints(ctx context.Context, tx *gorm.DB, centerID, studentID int64, amount int, source, note string) (int, error)
}

// Service реализует операции журнала.
type Service struct {
	db     *gorm.DB
	repo   *Repository
	audit  *audit.Recorder
	hook   ConductHook
	points PointsGranter
	idem   *idempotency.Store
	// notifier — уведомления о комментариях и замечаниях (BR-063); nil — не отправляются.
	notifier Notifier
	// clock — источник серверного времени (BR-046); в тестах подменяется через SetClock.
	clock func() time.Time
}

// NewService создаёт сервис журнала.
func NewService(repo *Repository, rec *audit.Recorder) *Service {
	return &Service{db: repo.DB(), repo: repo, audit: rec, clock: func() time.Time { return time.Now().UTC() }}
}

// SetConductHook подключает побочки «Проведён» (вызывается при сборке сервера).
func (s *Service) SetConductHook(h ConductHook) { s.hook = h }

// SetPointsGranter подключает начисление баллов лотами (CTR-FIN-030).
func (s *Service) SetPointsGranter(g PointsGranter) { s.points = g }

// SetIdempotency подключает хранилище ключей идемпотентности (начисление баллов).
func (s *Service) SetIdempotency(st *idempotency.Store) { s.idem = st }

// SetClock подменяет источник времени (тесты окна отметок BR-046).
func (s *Service) SetClock(now func() time.Time) { s.clock = now }

func (s *Service) now() time.Time { return s.clock() }

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

// writable запрещает мутации для заблокированного центра (BR-012).
func writable(center *CenterInfo, what string) error {
	if center.Status != "active" {
		return apierr.Conflict("Центр заблокирован: " + what + " нельзя")
	}
	return nil
}
