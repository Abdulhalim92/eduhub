// Package cashier — касса центра (CTR-FIN) и зарплаты преподавателей (CTR-PAY): приём оплат, чеки,
// скидка за баллы, кассовые смены с Z-отчётом, возвраты (сторно), схемы и начисление зарплаты.
// Деньги центра изолированы от платформы (BR-022). greenfield: поведение спроектировано от спеки.
package cashier

import (
	"github.com/line/eduhub-backend/pkg/money"
	"strconv"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Service реализует операции кассы и зарплат.
type Service struct {
	db    *gorm.DB
	repo  *Repository
	audit *audit.Recorder
	idem  *idempotency.Store
}

// NewService создаёт сервис кассы.
func NewService(repo *Repository, rec *audit.Recorder, idem *idempotency.Store) *Service {
	return &Service{db: repo.DB(), repo: repo, audit: rec, idem: idem}
}

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

// actorUID возвращает идентификатор автора действия или nil для актора без учётной записи (uid == 0).
func actorUID(a audit.Actor) *int64 {
	if a.UID == 0 {
		return nil
	}
	uid := a.UID
	return &uid
}

// writable запрещает кассовые операции заблокированному центру (BR-012) и центру с истёкшей подпиской
// в режиме «только чтение» или после блокировки входа (BR-034). Состояние подписки пересчитывает
// планировщик (cmd/worker); здесь оно только читается из среза центра.
func writable(center *CenterInfo, what string) error {
	if center.Status != "active" {
		return apierr.Conflict("Центр заблокирован: " + what + " нельзя")
	}
	if center.SubscriptionState == "read_only" || center.SubscriptionState == "suspended" {
		return apierr.Conflict("Подписка центра истекла (режим «только чтение»): " + what + " нельзя")
	}
	return nil
}

// defaultSettings — значения по умолчанию, если настройки кассы не заданы.
func defaultSettings(centerID int64) *CashSettings {
	return &CashSettings{CenterID: centerID, CoinRate: 10, MaxDiscountPct: 25, CoinTTLDays: 180, LargeReversal: money.FromSomoni(1000)}
}
