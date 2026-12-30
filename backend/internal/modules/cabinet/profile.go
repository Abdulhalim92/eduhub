package cabinet

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/pkg/money"
)

// LedgerItem — операция по балансу центра для карточки профиля (CTR-PRF-010, крит.4).
type LedgerItem struct {
	At           time.Time    `json:"at"`
	Type         string       `json:"type"`
	Amount       money.Somoni `json:"amount"`
	BalanceAfter money.Somoni `json:"balanceAfter"`
	Comment      string       `json:"comment"`
}

// RoleCount — число активных сотрудников по роли (для профиля).
type RoleCount struct {
	Key   string `json:"key"`
	Label string `json:"label"`
	Count int    `json:"count"`
}

// ProfileCard — карточка центра (CTR-PRF-010).
type ProfileCard struct {
	Direction   string      `json:"direction"`
	Description string      `json:"description"`
	FoundedYear *int        `json:"foundedYear"`
	Students    int         `json:"students"`
	Logo        string      `json:"logo"`
	Banner      string      `json:"banner"`
	StaffRoles  []RoleCount `json:"staffRoles"`
}

// ProfileResponse — ответ cabinet.profile. Показатели/лимиты/баланс — в center (centerDto).
type ProfileResponse struct {
	Center  centers.DTO  `json:"center"`
	Profile ProfileCard  `json:"profile"`
	Ledger  []LedgerItem `json:"ledger"`
}

// Profile возвращает профиль центра (CTR-PRF-010). Если профиль ещё не заполнен (центры,
// подключённые до появления автосоздания профиля), отдаёт карточку с пустыми полями, а не 404:
// экран «Профиль центра» должен открываться у любого существующего центра.
func (s *Service) Profile(ctx context.Context, centerID int64) (ProfileResponse, error) {
	p, err := s.repo.Profile(ctx, centerID)
	if err != nil {
		return ProfileResponse{}, err
	}
	if p == nil {
		p = &CenterProfile{CenterID: centerID}
	}
	centerDTO, err := s.centers.DTOByID(ctx, centerID)
	if err != nil {
		return ProfileResponse{}, err
	}
	students, err := s.repo.StudentsByCenter(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return ProfileResponse{}, err
	}
	staff, err := s.repo.ActiveStaff(ctx, centerID, access.BranchFilter(ctx))
	if err != nil {
		return ProfileResponse{}, err
	}
	byRole := map[string]int{}
	for _, st := range staff {
		byRole[st.Role]++
	}
	roles := []RoleCount{
		{Key: RoleTeacher, Label: "Преподаватели", Count: byRole[RoleTeacher]},
		{Key: RoleAdmin, Label: "Администраторы", Count: byRole[RoleAdmin]},
	}
	rows, err := s.repo.LedgerTail(ctx, centerID, 5)
	if err != nil {
		return ProfileResponse{}, err
	}
	ledger := make([]LedgerItem, 0, len(rows))
	for _, e := range rows {
		ledger = append(ledger, LedgerItem{
			At: e.At, Type: e.Type, Amount: e.AmountDiram, BalanceAfter: e.BalanceAfterDiram, Comment: e.Comment,
		})
	}
	return ProfileResponse{
		Center: centerDTO,
		Profile: ProfileCard{
			Direction: p.Direction, Description: p.Description, FoundedYear: p.FoundedYear,
			Students: len(students), Logo: p.Logo, Banner: p.Banner, StaffRoles: roles,
		},
		Ledger: ledger,
	}, nil
}

// ProfileCentersResponse — ответ cabinet.profileCenters (переключатель кабинетов).
type ProfileCentersResponse struct {
	Items []ProfileCenterItem `json:"items"`
}

// ProfileCenterItem — центр в переключателе.
type ProfileCenterItem struct {
	ID    int64  `json:"id"`
	Name  string `json:"name"`
	City  string `json:"city"`
	Owner string `json:"owner"`
	Plan  string `json:"plan"`
	// Status — статус центра платформой (active|blocked). SubscriptionState — состояние подписки
	// (BR-034: active|grace|read_only|suspended): по нему фронт заранее прячет меню заблокированного
	// центра, не дожидаясь 409 на /centers/{id}/dashboard (он закрыт общим гейтом записи).
	Status            string `json:"status"`
	SubscriptionState string `json:"subscriptionState"`
	Direction         string `json:"direction"`
	Logo              string `json:"logo"`
}

// ProfileCenters возвращает центры для переключателя (eduhub.html): SuperAdmin (all=true) — все,
// сотрудник центра — только свой центр tenantID (BR-022).
func (s *Service) ProfileCenters(ctx context.Context, all bool, tenantID *int64) (ProfileCentersResponse, error) {
	rows, err := s.repo.ProfileCenters(ctx, all, tenantID)
	if err != nil {
		return ProfileCentersResponse{}, err
	}
	items := make([]ProfileCenterItem, 0, len(rows))
	for _, r := range rows {
		items = append(items, ProfileCenterItem{
			ID: r.ID, Name: r.Name, City: r.City, Owner: r.Owner, Plan: r.PlanName,
			Status: r.Status, SubscriptionState: r.SubscriptionState, Direction: r.Direction, Logo: r.Logo,
		})
	}
	return ProfileCentersResponse{Items: items}, nil
}
