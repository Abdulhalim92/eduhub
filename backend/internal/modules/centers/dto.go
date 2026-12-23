package centers

import (
	"time"

	"github.com/line/eduhub-backend/pkg/money"
)

// PendingChange — открытый счёт центра на смену тарифа (pendingChange в centerDto).
type PendingChange struct {
	InvoiceID string       `json:"invoiceId"`
	PlanID    string       `json:"planId"`
	PlanName  string       `json:"planName"`
	Amount    money.Somoni `json:"amount"`
	Deferred  bool         `json:"deferred"`
	DueAt     *time.Time   `json:"dueAt"`
	Overdue   bool         `json:"overdue"`
}

// UsageItem — использование одного лимита (как в api.js usageOf).
// Near — «У лимита» (>= порога, но не исчерпан), Full — «Лимит исчерпан» (BR-021).
type UsageItem struct {
	Key   string `json:"key"`
	Label string `json:"label"`
	Used  int    `json:"used"`
	Limit int    `json:"limit"`
	Pct   int    `json:"pct"`
	Near  bool   `json:"near"`
	Full  bool   `json:"full"`
}

// Limits — лимиты тарифа центра.
type Limits struct {
	Staff     int `json:"staff"`
	StorageGB int `json:"storageGb"`
	Branches  int `json:"branches"`
}

// DTO — центр для ответа (centerDto). Деньги — целые сомони.
// Поля offer/pendingChange/smsBalance появятся с денежным и SMS-модулями;
// пока отдаются нейтральные значения, чтобы не ломать форму ответа.
type DTO struct {
	ID      int64   `json:"id"`
	Name    string  `json:"name"`
	City    string  `json:"city"`
	Owner   string  `json:"owner"`
	Phone   string  `json:"phone"`
	Plan    string  `json:"plan"`
	Manager *string `json:"manager"`
	Status  string  `json:"status"`
	// subscriptionState — состояние подписки (BR-034): active|grace|read_only|suspended.
	// По нему кабинет пускает владельца заблокированного центра только в «Баланс и счета».
	SubscriptionState string     `json:"subscriptionState"`
	StaffUsed         int        `json:"staffUsed"`
	StorageUsedGB     int        `json:"storageUsedGb"`
	BranchesUsed      int        `json:"branchesUsed"`
	Lessons7d         int        `json:"lessons7d"`
	LoginDays         int        `json:"loginDays"`
	NeverLogged       bool       `json:"neverLogged"`
	ExpiresIn         *int       `json:"expiresIn"`
	DowngradedAt      *time.Time `json:"downgradedAt"`
	Contacted         bool       `json:"contacted"`
	Reminded          bool       `json:"reminded"`

	Balance       money.Somoni `json:"balance"`
	MonthlyPrice  money.Somoni `json:"monthlyPrice"`
	Available     money.Somoni `json:"available"`
	FinanceStatus string       `json:"financeStatus"`
	SMSBalance    int          `json:"smsBalance"`

	IsChurn    bool        `json:"isChurn"`
	IsExpiring bool        `json:"isExpiring"`
	NearLimit  bool        `json:"nearLimit"`
	Staff      [2]int      `json:"staff"`
	StaffPct   int         `json:"staffPct"`
	Limits     Limits      `json:"limits"`
	Usage      []UsageItem `json:"usage"`
	Worst      UsageItem   `json:"worst"`
	RiskScore  *int        `json:"riskScore"`
	RiskLevel  *string     `json:"riskLevel"`

	// offer — адресное предложение смены тарифа (near-limit); null, если оффера нет.
	Offer         *Offer         `json:"offer"`
	PendingChange *PendingChange `json:"pendingChange"`
	// suggestion — рекомендованный тариф для центра у лимита (GET /plans/near-limit): следующий
	// уровень дороже текущего и разница в цене. null вне near-limit или на самом дорогом тарифе.
	Suggestion *Suggestion `json:"suggestion"`
}

// Offer — предложенный центру тариф (PLT-DSH, near-limit).
type Offer struct {
	PlanID   string `json:"planId"`
	PlanName string `json:"planName"`
}

// Suggestion — рекомендованный центру тариф и разница в цене к текущему (PLT-DSH, near-limit, BR-021).
type Suggestion struct {
	PlanID string       `json:"planId"`
	Name   string       `json:"name"`
	Price  money.Somoni `json:"price"` // в JSON — целые сомони
	Delta  money.Somoni `json:"delta"` // сомони: цена рекомендованного минус цена текущего тарифа
}

// ListMeta — сводка над списком центров.
type ListMeta struct {
	ActiveSubs int `json:"activeSubs"`
	NewMonth   int `json:"newMonth"`
	Overdraft  int `json:"overdraft"`
}

// ListResponse — ответ centers.list.
type ListResponse struct {
	Items         []DTO    `json:"items"`
	Total         int      `json:"total"`
	Page          int      `json:"page"`
	PageSize      int      `json:"pageSize"`
	PlatformTotal int      `json:"platformTotal"`
	Meta          ListMeta `json:"meta"`
}

// ChurnMeta — плитки экрана «Риск оттока» (PLT-DSH-020).
type ChurnMeta struct {
	Total          int          `json:"total"`
	High           int          `json:"high"`
	MRRAtRisk      money.Somoni `json:"mrrAtRisk"`
	WithoutManager int          `json:"withoutManager"`
	Contacted      int          `json:"contacted"`
	ActiveCenters  int          `json:"activeCenters"`
}

// ChurnResponse — ответ GET /centers/churn.
type ChurnResponse struct {
	Items []DTO     `json:"items"`
	Meta  ChurnMeta `json:"meta"`
}

// ExpiringMeta — плитки экрана «Истекающие подписки» (PLT-DSH-030).
type ExpiringMeta struct {
	Count    int          `json:"count"`
	Within7  int          `json:"within7"`
	Amount   money.Somoni `json:"amount"`
	Invoiced int          `json:"invoiced"`
	Expired  int          `json:"expired"`
}

// ExpiringResponse — ответ GET /centers/expiring.
type ExpiringResponse struct {
	Items []DTO        `json:"items"`
	Meta  ExpiringMeta `json:"meta"`
}

// NearLimitMeta — плитки экрана «Центры у лимита» (PLT-DSH, BR-021). Threshold — применённый порог
// использования в процентах (по умолчанию 80), эхо параметра запроса.
type NearLimitMeta struct {
	Count     int `json:"count"`
	WithOffer int `json:"withOffer"`
	Threshold int `json:"threshold"`
}

// NearLimitResponse — ответ GET /plans/near-limit.
type NearLimitResponse struct {
	Items []DTO         `json:"items"`
	Meta  NearLimitMeta `json:"meta"`
}

// SetManagerRequest — тело PUT /centers/{id}/manager.
type SetManagerRequest struct {
	Manager *string `json:"manager"`
}

// StatusRequest — тело POST /centers/{id}/status (блокировка/разблокировка).
type StatusRequest struct {
	Status string `json:"status"`
	Reason string `json:"reason"`
}

// ConnectInput — данные мастера подключения центра (PLT-CTR-020).
type ConnectInput struct {
	Name       string `json:"name"`
	City       string `json:"city"`
	Owner      string `json:"owner"`
	Phone      string `json:"phone"`
	AdminLogin string `json:"adminLogin"`
}

// ConnectResult — созданный центр и одноразовые данные входа администратора (показываются единожды).
type ConnectResult struct {
	Center   DTO    `json:"center"`
	Login    string `json:"login"`
	Password string `json:"password"`
}

// SendOffersRequest — тело POST /centers/offers: кому и какой тариф предложить (planId пуст — рекомендованный).
type SendOffersRequest struct {
	IDs    []int64 `json:"ids"`
	PlanID string  `json:"planId"`
}

// SendOffersResult — сколько предложений отправлено и сколько пропущено (неподходящие центры).
type SendOffersResult struct {
	Sent    int `json:"sent"`
	Skipped int `json:"skipped"`
}

// RemindRequest — тело POST /centers/remind: напомнить выбранным центрам о продлении подписки.
type RemindRequest struct {
	IDs []int64 `json:"ids"`
}

// RemindResult — сколько центров отмечено напоминанием (уже напомненные не считаются повторно).
type RemindResult struct {
	Reminded int `json:"reminded"`
}

// SupportRequest — тело POST /support/sessions (вход в режим поддержки).
type SupportRequest struct {
	CenterID int64  `json:"centerId"`
	Reason   string `json:"reason"`
}

// SupportSession — ответ на вход в режим поддержки (PLT-CTR-050).
type SupportSession struct {
	OK        bool      `json:"ok"`
	CenterID  int64     `json:"centerId"`
	Center    string    `json:"center"`
	ExpiresAt time.Time `json:"expiresAt"`
}

func toDTO(r Row) DTO {
	days, never := loginDays(r.LastLoginAt)
	usage := []UsageItem{
		{Key: "staff", Label: "Сотрудники", Used: r.StaffUsed, Limit: r.LimitStaff, Pct: pct(r.StaffUsed, r.LimitStaff)},
		{Key: "storage", Label: "Хранилище, ГБ", Used: r.StorageUsedGB, Limit: r.LimitStorageGB, Pct: pct(r.StorageUsedGB, r.LimitStorageGB)},
		{Key: "branches", Label: "Филиалы", Used: r.BranchesUsed, Limit: r.LimitBranches, Pct: pct(r.BranchesUsed, r.LimitBranches)},
	}
	for i := range usage {
		usage[i].Near = usage[i].Pct >= nearLimitPct && usage[i].Pct < 100
		usage[i].Full = usage[i].Pct >= 100
	}
	worst := usage[0]
	for _, u := range usage[1:] {
		if u.Pct > worst.Pct {
			worst = u
		}
	}

	// Овердрафт отключён (спека 2.9, BR-005): доступно = баланс, отрицательный баланс — просто «overdraft».
	financeStatus := "ok"
	if r.BalanceDiram < 0 {
		financeStatus = "overdraft"
	}

	var offer *Offer
	if r.OfferPlanID != nil {
		name := ""
		if r.OfferPlanName != nil {
			name = *r.OfferPlanName
		}
		offer = &Offer{PlanID: *r.OfferPlanID, PlanName: name}
	}

	churn := isChurn(r)
	var scorePtr *int
	var levelPtr *string
	if churn {
		s := riskScore(r)
		scorePtr = &s
		l := riskLevel(s)
		levelPtr = &l
	}

	return DTO{
		ID:                r.ID,
		Name:              r.Name,
		City:              r.City,
		Owner:             r.Owner,
		Phone:             r.Phone,
		Plan:              r.PlanName,
		Manager:           r.ManagerName,
		Status:            r.Status,
		SubscriptionState: r.SubscriptionState,
		StaffUsed:         r.StaffUsed,
		StorageUsedGB:     r.StorageUsedGB,
		BranchesUsed:      r.BranchesUsed,
		Lessons7d:         r.Lessons7d,
		LoginDays:         days,
		NeverLogged:       never,
		ExpiresIn:         expiresInDays(r.ExpiresAt),
		DowngradedAt:      r.DowngradedAt,
		Contacted:         r.Contacted,
		Reminded:          r.Reminded,

		Balance:       r.BalanceDiram,
		MonthlyPrice:  r.PlanPriceDiram,
		Available:     r.BalanceDiram,
		FinanceStatus: financeStatus,
		SMSBalance:    0,

		IsChurn:    churn,
		IsExpiring: isExpiring(r, expiringWithin),
		NearLimit:  nearLimit(r, nearLimitPct),
		Staff:      [2]int{r.StaffUsed, r.LimitStaff},
		StaffPct:   pct(r.StaffUsed, r.LimitStaff),
		Limits:     Limits{Staff: r.LimitStaff, StorageGB: r.LimitStorageGB, Branches: r.LimitBranches},
		Usage:      usage,
		Worst:      worst,
		RiskScore:  scorePtr,
		RiskLevel:  levelPtr,
		Offer:      offer,
	}
}
