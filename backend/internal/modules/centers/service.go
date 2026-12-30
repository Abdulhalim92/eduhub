package centers

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5/pgconn"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/phone"
	"gorm.io/gorm"
)

func itoa(n int64) string { return strconv.FormatInt(n, 10) }

// ListQuery — параметры фильтрации и пагинации для centers.list.
type ListQuery struct {
	Q        string
	Plan     string // название тарифа или "all"
	City     string // город или "all"
	Filter   string // all|expiring|churn|blocked|overdraft
	Page     int
	PageSize int
}

// AdminProvisioner создаёт владельца центра с одноразовым паролем в транзакции подключения
// (реализует auth; инъекция избегает цикла centers↔auth, PLT-CTR-020).
type AdminProvisioner interface {
	ProvisionCenterAdmin(ctx context.Context, tx *gorm.DB, centerID int64, name, login string) (normLogin, password string, err error)
	// ResetCenterAdmin перевыдаёт владельцу одноразовый пароль (POST /centers/{id}/admin-access).
	ResetCenterAdmin(ctx context.Context, actor audit.Actor, centerID int64, reason string) (login, password string, err error)
}

// AdminAccessRequest — тело POST /centers/{id}/admin-access (сброс доступа владельца).
type AdminAccessRequest struct {
	Reason string `json:"reason"`
}

// AdminAccessResult — выданные владельцу данные для входа (пароль показывается один раз).
type AdminAccessResult struct {
	Login      string `json:"login"`
	Password   string `json:"password"`
	MustChange bool   `json:"mustChange"`
}

// ResetAdminAccess перевыдаёт владельцу центра одноразовый пароль через провижинер (auth).
func (s *Service) ResetAdminAccess(ctx context.Context, actor audit.Actor, centerID int64, reason string) (AdminAccessResult, error) {
	if s.provisioner == nil {
		return AdminAccessResult{}, apierr.New(apierr.CodeInternal, "Выдача доступа администратору не настроена")
	}
	if _, err := s.repo.RowByID(ctx, centerID); err != nil {
		return AdminAccessResult{}, err
	}
	login, password, err := s.provisioner.ResetCenterAdmin(ctx, actor, centerID, reason)
	if err != nil {
		return AdminAccessResult{}, err
	}
	return AdminAccessResult{Login: login, Password: password, MustChange: true}, nil
}

// ProfileInitializer создаёт пустой профиль центра в транзакции подключения
// (реализует cabinet; инъекция избегает цикла centers↔cabinet). Без него профиль
// нового центра пришлось бы заполнять вручную, и cabinet.Profile отдавал бы 404.
type ProfileInitializer interface {
	InitCenterProfile(ctx context.Context, tx *gorm.DB, centerID int64) error
}

// Service — чтение и правка центров (нефинансовая часть этого инкремента).
type Service struct {
	repo        *Repository
	audit       *audit.Recorder
	provisioner AdminProvisioner
	profiles    ProfileInitializer

	renewals     RenewalCanceller
	limits       PlanLimitsApplier
	downNotifier DowngradeNotifier
}

// NewService создаёт сервис центров.
func NewService(repo *Repository, rec *audit.Recorder) *Service {
	return &Service{repo: repo, audit: rec}
}

// SetAdminProvisioner внедряет выдачу доступа администратору (вызывается при сборке сервера).
func (s *Service) SetAdminProvisioner(p AdminProvisioner) { s.provisioner = p }

// SetProfileInitializer внедряет создание пустого профиля центра при подключении (сборка сервера).
func (s *Service) SetProfileInitializer(p ProfileInitializer) { s.profiles = p }

// List фильтрует, сортирует и пагинирует центры. Правила (отток, истечение,
// у лимита) считаются в Go — единый источник истины с DTO (rules.go).
func (s *Service) List(ctx context.Context, q ListQuery) (ListResponse, error) {
	rows, err := s.repo.AllRows(ctx)
	if err != nil {
		return ListResponse{}, err
	}

	term := strings.ToLower(strings.TrimSpace(q.Q))
	filtered := make([]Row, 0, len(rows))
	overdraftTotal := 0
	activeSubs := 0
	for _, r := range rows {
		if r.BalanceDiram < 0 {
			overdraftTotal++
		}
		if isActive(r) && r.PlanPriceDiram > 0 {
			activeSubs++
		}
		if !matches(r, term, q.Plan, q.City, q.Filter) {
			continue
		}
		filtered = append(filtered, r)
	}

	total := len(filtered)
	start := (q.Page - 1) * q.PageSize
	if start > total {
		start = total
	}
	end := start + q.PageSize
	if end > total {
		end = total
	}
	page := filtered[start:end]

	pending, err := s.repo.PendingPlanChanges(ctx)
	if err != nil {
		return ListResponse{}, err
	}
	smsBal, err := s.repo.SMSBalances(ctx)
	if err != nil {
		return ListResponse{}, err
	}
	items := make([]DTO, 0, len(page))
	for _, r := range page {
		dto := toDTO(r)
		if pc, ok := pending[r.ID]; ok {
			pcCopy := pc
			dto.PendingChange = &pcCopy
		}
		dto.SMSBalance = smsBal[r.ID]
		items = append(items, dto)
	}

	return ListResponse{
		Items:         items,
		Total:         total,
		Page:          q.Page,
		PageSize:      q.PageSize,
		PlatformTotal: len(rows),
		Meta: ListMeta{
			ActiveSubs: activeSubs,
			NewMonth:   0, // появится с датой подключения и реальным трафиком
			Overdraft:  overdraftTotal,
		},
	}, nil
}

// Queues — агрегаты платформы для дашборда (PLT-DSH-010): KPI и счётчики очередей.
// Правила очередей — те же, что и для фильтров списка (rules.go), единый источник истины.
type Queues struct {
	Centers      int
	ActiveSubs   int
	Overdraft    int
	SMSRemaining int
	Expiring     int
	Churn        int
	NearLimit    int
	Blocked      int
}

// Queues считает сводные показатели по всем центрам одним проходом.
func (s *Service) Queues(ctx context.Context) (Queues, error) {
	rows, err := s.repo.AllRows(ctx)
	if err != nil {
		return Queues{}, err
	}
	q := Queues{Centers: len(rows)}
	for _, r := range rows {
		if r.BalanceDiram < 0 {
			q.Overdraft++
		}
		if isActive(r) && r.PlanPriceDiram > 0 {
			q.ActiveSubs++
		}
		if isExpiring(r, expiringWithin) {
			q.Expiring++
		}
		if isChurn(r) {
			q.Churn++
		}
		if nearLimit(r, nearLimitPct) {
			q.NearLimit++
		}
		if r.Status == "blocked" {
			q.Blocked++
		}
	}
	sms, err := s.repo.SMSBalances(ctx)
	if err != nil {
		return Queues{}, err
	}
	for _, v := range sms {
		q.SMSRemaining += v
	}
	return q, nil
}

// Churn возвращает центры в зоне оттока (PLT-DSH-020) с плитками и фильтром (all|nomanager|contacted).
// Сортировка — по убыванию риска. Плитки считаются по всей зоне оттока, список — по фильтру.
func (s *Service) Churn(ctx context.Context, filter string) (ChurnResponse, error) {
	rows, err := s.repo.AllRows(ctx)
	if err != nil {
		return ChurnResponse{}, err
	}
	var meta ChurnMeta
	var selected []Row
	for _, r := range rows {
		if isActive(r) {
			meta.ActiveCenters++
		}
		if !isChurn(r) {
			continue
		}
		meta.Total++
		if riskScore(r) >= riskHighFrom {
			meta.High++
		}
		meta.MRRAtRisk += r.PlanPriceDiram
		if !hasManager(r) {
			meta.WithoutManager++
		}
		if r.Contacted {
			meta.Contacted++
		}
		switch filter {
		case "nomanager":
			if hasManager(r) {
				continue
			}
		case "contacted":
			if !r.Contacted {
				continue
			}
		}
		selected = append(selected, r)
	}
	sort.SliceStable(selected, func(i, j int) bool {
		return riskScore(selected[i]) > riskScore(selected[j])
	})
	items := make([]DTO, 0, len(selected))
	for _, r := range selected {
		items = append(items, toDTO(r))
	}
	return ChurnResponse{Items: items, Meta: meta}, nil
}

// Expiring возвращает центры с истекающей подпиской в окне withinDays (PLT-DSH-030) с плитками.
// Сортировка — по возрастанию дней до конца подписки (раньше истекает — выше).
func (s *Service) Expiring(ctx context.Context, withinDays int) (ExpiringResponse, error) {
	if withinDays <= 0 {
		withinDays = expiringWithin
	}
	rows, err := s.repo.AllRows(ctx)
	if err != nil {
		return ExpiringResponse{}, err
	}
	invoiced, err := s.repo.RenewalInvoicedCenters(ctx)
	if err != nil {
		return ExpiringResponse{}, err
	}
	var meta ExpiringMeta
	var selected []Row
	for _, r := range rows {
		if isExpiring(r, 7) {
			meta.Within7++
		}
		if !isExpiring(r, withinDays) {
			continue
		}
		meta.Count++
		meta.Amount += r.PlanPriceDiram
		if invoiced[r.ID] {
			meta.Invoiced++
		}
		if ed := expiresInDays(r.ExpiresAt); ed != nil && *ed < 0 {
			meta.Expired++
		}
		selected = append(selected, r)
	}
	sort.SliceStable(selected, func(i, j int) bool {
		return derefInt(expiresInDays(selected[i].ExpiresAt)) < derefInt(expiresInDays(selected[j].ExpiresAt))
	})
	items := make([]DTO, 0, len(selected))
	for _, r := range selected {
		items = append(items, toDTO(r))
	}
	return ExpiringResponse{Items: items, Meta: meta}, nil
}

// NearLimit возвращает центры «у лимита» (BR-021): использование сотрудников, хранилища или филиалов
// достигло порога threshold (в процентах). Каждому центру подбирается рекомендованный тариф
// (следующий уровень дороже текущего) с разницей в цене. Сортировка — по убыванию худшего процента
// использования. Экран PLT-DSH.
func (s *Service) NearLimit(ctx context.Context, threshold int) (NearLimitResponse, error) {
	rows, err := s.repo.AllRows(ctx)
	if err != nil {
		return NearLimitResponse{}, err
	}
	plans, err := s.repo.AllActivePlans(ctx)
	if err != nil {
		return NearLimitResponse{}, err
	}
	var selected []Row
	for _, r := range rows {
		if nearLimit(r, threshold) {
			selected = append(selected, r)
		}
	}
	items := make([]DTO, 0, len(selected))
	meta := NearLimitMeta{Threshold: threshold}
	for _, r := range selected {
		dto := toDTO(r)
		dto.Suggestion = suggestPlan(r, plans)
		if dto.Offer != nil {
			meta.WithOffer++
		}
		items = append(items, dto)
	}
	meta.Count = len(items)
	sort.SliceStable(items, func(i, j int) bool { return items[i].Worst.Pct > items[j].Worst.Pct })
	return NearLimitResponse{Items: items, Meta: meta}, nil
}

// suggestPlan подбирает рекомендованный тариф центру у лимита: самый дешёвый активный тариф дороже
// текущего (следующий уровень). plans отсортированы по цене по возрастанию. nil — центр уже на самом
// дорогом тарифе (повышать некуда).
func suggestPlan(r Row, plans []PlanRef) *Suggestion {
	for _, p := range plans {
		if p.PriceDiram > r.PlanPriceDiram {
			return &Suggestion{
				PlanID: p.ID,
				Name:   p.Name,
				Price:  p.PriceDiram,
				Delta:  p.PriceDiram - r.PlanPriceDiram,
			}
		}
	}
	return nil
}

func hasManager(r Row) bool {
	return r.ManagerName != nil && strings.TrimSpace(*r.ManagerName) != ""
}

func derefInt(p *int) int {
	if p == nil {
		return 0
	}
	return *p
}

func matches(r Row, term, plan, city, filter string) bool {
	if term != "" {
		hay := strings.ToLower(r.Name + " " + r.City + " " + r.Owner)
		if !strings.Contains(hay, term) {
			return false
		}
	}
	if plan != "" && plan != "all" && r.PlanName != plan {
		return false
	}
	if city != "" && city != "all" && r.City != city {
		return false
	}
	switch filter {
	case "", "all":
		return true
	case "expiring":
		return isExpiring(r, expiringWithin)
	case "churn":
		return isChurn(r)
	case "blocked":
		return r.Status == "blocked"
	case "overdraft":
		return r.BalanceDiram < 0
	default:
		return true
	}
}

// NameAvailable сообщает, свободно ли название центра.
func (s *Service) NameAvailable(ctx context.Context, name string) (bool, error) {
	exists, err := s.repo.NameExists(ctx, strings.TrimSpace(name))
	if err != nil {
		return false, err
	}
	return !exists, nil
}

// Connect подключает новый центр на бесплатном «Старт» и выдаёт владельцу одноразовый доступ
// (PLT-CTR-020, BR-039). Создание центра и администратора атомарно (одна транзакция).
func (s *Service) Connect(ctx context.Context, actor audit.Actor, in ConnectInput) (ConnectResult, error) {
	if s.provisioner == nil {
		return ConnectResult{}, apierr.New(apierr.CodeInternal, "Выдача доступа администратору не настроена")
	}
	name := strings.TrimSpace(in.Name)
	fields := map[string]string{}
	if n := len([]rune(name)); n < 3 || n > 80 {
		fields["name"] = "Название — от 3 до 80 символов"
	}
	if strings.TrimSpace(in.City) == "" {
		fields["city"] = "Укажите город"
	}
	if strings.TrimSpace(in.Owner) == "" {
		fields["owner"] = "Укажите владельца"
	}
	phoneDisplay, _, phoneOK := phone.ParseTJ(in.Phone)
	if !phoneOK {
		fields["phone"] = "Телефон: +992 и 9 цифр"
	}
	if len(fields) > 0 {
		return ConnectResult{}, apierr.Validation("Проверьте данные центра", fields)
	}
	exists, err := s.repo.NameExists(ctx, name)
	if err != nil {
		return ConnectResult{}, err
	}
	if exists {
		return ConnectResult{}, errNameTaken()
	}

	var out ConnectResult
	err = s.repo.DB().Transaction(func(tx *gorm.DB) error {
		c := &Center{
			Name: name, City: strings.TrimSpace(in.City), Owner: strings.TrimSpace(in.Owner),
			Phone: phoneDisplay, PlanID: "start", Status: "active",
		}
		if err := s.repo.CreateTx(ctx, tx, c); err != nil {
			var pgErr *pgconn.PgError
			if errors.As(err, &pgErr) && pgErr.Code == "23505" && pgErr.ConstraintName == "centers_name_key" {
				return errNameTaken()
			}
			return err
		}
		login, password, err := s.provisioner.ProvisionCenterAdmin(ctx, tx, c.ID, c.Owner, in.AdminLogin)
		if err != nil {
			return err
		}
		// Пустой профиль сразу при подключении: иначе cabinet.Profile даёт 404, а центр не виден в переключателе.
		if s.profiles != nil {
			if err := s.profiles.InitCenterProfile(ctx, tx, c.ID); err != nil {
				return err
			}
		}
		dto, err := s.DTOByIDTx(ctx, tx, c.ID)
		if err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "center.connected", EntityType: "center", EntityID: itoa(c.ID), EntityName: c.Name,
			After: map[string]any{"plan": "start", "status": "active"}, Reason: "Подключение центра на «Старт»",
		}); err != nil {
			return err
		}
		out = ConnectResult{Center: dto, Login: login, Password: password}
		return nil
	})
	if err != nil {
		return ConnectResult{}, err
	}
	return out, nil
}

func errNameTaken() *apierr.Error {
	return apierr.Validation("Проверьте данные центра", map[string]string{"name": "Название уже занято"})
}

// SendOffers ставит адресное предложение смены тарифа выбранным центрам (PLT-DSH, near-limit).
// Пропускает центр, если он не активен, по нему уже выставлен счёт на смену тарифа или нет тарифа
// дороже текущего (или указанный planId не подходит). Возвращает число отправленных и пропущенных.
func (s *Service) SendOffers(ctx context.Context, actor audit.Actor, ids []int64, planID string) (SendOffersResult, error) {
	var res SendOffersResult
	err := s.repo.DB().Transaction(func(tx *gorm.DB) error {
		for _, id := range ids {
			row, err := s.repo.RowByIDTx(ctx, tx, id)
			if err != nil {
				return err
			}
			if !isActive(*row) {
				res.Skipped++
				continue
			}
			pc, err := s.repo.PendingPlanChangeForTx(ctx, tx, id)
			if err != nil {
				return err
			}
			if pc != nil {
				res.Skipped++
				continue
			}
			above, err := s.repo.ActivePlansAbove(ctx, tx, row.PlanPriceDiram)
			if err != nil {
				return err
			}
			var pick *PlanRef
			if planID != "" {
				for i := range above {
					if above[i].ID == planID {
						pick = &above[i]
						break
					}
				}
			} else if len(above) > 0 {
				pick = &above[0]
			}
			if pick == nil {
				res.Skipped++
				continue
			}
			if err := s.repo.SetOfferTx(ctx, tx, id, pick.ID); err != nil {
				return err
			}
			if err := s.audit.Log(ctx, tx, audit.Event{
				Actor: actor, Action: "center.offer_sent", EntityType: "center", EntityID: itoa(id), EntityName: row.Name,
				After: map[string]any{"plan": pick.ID}, Reason: "Предложение тарифа «" + pick.Name + "»",
			}); err != nil {
				return err
			}
			res.Sent++
		}
		return nil
	})
	if err != nil {
		return SendOffersResult{}, err
	}
	return res, nil
}

// SetManager назначает или снимает менеджера центра (PUT /centers/{id}/manager).
func (s *Service) SetManager(ctx context.Context, actor audit.Actor, id int64, managerName *string) (DTO, error) {
	c, err := s.repo.FindByID(ctx, id)
	if err != nil {
		return DTO{}, err
	}
	before := c.ManagerID
	if managerName != nil && strings.TrimSpace(*managerName) != "" {
		m, err := s.repo.ManagerByName(ctx, strings.TrimSpace(*managerName))
		if err != nil {
			return DTO{}, err
		}
		c.ManagerID = &m.ID
	} else {
		c.ManagerID = nil
	}
	if err := s.repo.Save(ctx, c); err != nil {
		return DTO{}, err
	}
	if err := s.audit.Log(ctx, s.repo.DB(), audit.Event{
		Actor:      actor,
		Action:     "center.manager_changed",
		EntityType: "center",
		EntityID:   itoa(c.ID),
		EntityName: c.Name,
		Before:     map[string]any{"managerId": before},
		After:      map[string]any{"managerId": c.ManagerID},
	}); err != nil {
		return DTO{}, err
	}
	return s.byID(ctx, id)
}

// RemindCenters отмечает напоминанием выбранные центры (POST /centers/remind): о продлении/истечении
// подписки. Фактическая доставка — по расписанию; здесь ставится флаг reminded и пишется аудит.
func (s *Service) RemindCenters(ctx context.Context, actor audit.Actor, ids []int64) (RemindResult, error) {
	var res RemindResult
	err := s.repo.DB().Transaction(func(tx *gorm.DB) error {
		n, err := s.repo.MarkReminded(ctx, tx, ids)
		if err != nil {
			return err
		}
		res.Reminded = n
		if n == 0 {
			return nil
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "center.reminded", EntityType: "center",
			After: map[string]any{"count": n}, Reason: "Напоминание о продлении подписки",
		})
	})
	return res, err
}

// MarkContacted отмечает, что с центром связались (POST /centers/{id}/contact).
func (s *Service) MarkContacted(ctx context.Context, id int64) (DTO, error) {
	c, err := s.repo.FindByID(ctx, id)
	if err != nil {
		return DTO{}, err
	}
	c.Contacted = true
	if err := s.repo.Save(ctx, c); err != nil {
		return DTO{}, err
	}
	return s.byID(ctx, id)
}

// SetStatus блокирует или разблокирует центр (PLT-CTR-030, BR-011/BR-012, A7). Причина обязательна;
// повтор того же статуса — конфликт. Разблокировка допускается с причиной и записью в аудит (A7).
func (s *Service) SetStatus(ctx context.Context, actor audit.Actor, id int64, status, reason string) (DTO, error) {
	status = strings.TrimSpace(status)
	if status != "active" && status != "blocked" {
		return DTO{}, apierr.Field("Недопустимый статус", "status", "active | blocked")
	}
	reason = strings.TrimSpace(reason)
	if len([]rune(reason)) < 5 {
		return DTO{}, apierr.Field("Укажите причину (не короче 5 символов)", "reason", "мин. 5 символов")
	}
	c, err := s.repo.FindByID(ctx, id)
	if err != nil {
		return DTO{}, err
	}
	if c.Status == status {
		return DTO{}, apierr.Conflict("Центр уже " + statusLabel(status))
	}
	before := c.Status
	c.Status = status
	if err := s.repo.Save(ctx, c); err != nil {
		return DTO{}, err
	}
	action := "center.blocked"
	if status == "active" {
		action = "center.unblocked"
	}
	if err := s.audit.Log(ctx, s.repo.DB(), audit.Event{
		Actor:      actor,
		Action:     action,
		EntityType: "center",
		EntityID:   itoa(c.ID),
		EntityName: c.Name,
		Before:     map[string]any{"status": before},
		After:      map[string]any{"status": status},
		Reason:     reason,
	}); err != nil {
		return DTO{}, err
	}
	return s.byID(ctx, id)
}

// SupportSessionTTL — срок сессии режима поддержки (PLT-CTR-050, по умолчанию 30 минут).
const SupportSessionTTL = 30 * time.Minute

// EnterSupport фиксирует вход SuperAdmin в режим поддержки центра (PLT-CTR-050). Причина обязательна
// (критерий 4), заблокированный центр недоступен (BR-012). Запись идёт в журнал аудита (support.entered).
// Создаёт сессию поддержки на 30 минут (support_sessions): по ней access.SupportGate пускает SuperAdmin
// в кабинет центра только на чтение и без финансов (BR-022). Сессия и запись аудита — в одной транзакции.
func (s *Service) EnterSupport(ctx context.Context, actor audit.Actor, id int64, reason string) (SupportSession, error) {
	reason = strings.TrimSpace(reason)
	if len([]rune(reason)) < 5 {
		return SupportSession{}, apierr.Field("Укажите причину входа (не короче 5 символов)", "reason", "мин. 5 символов")
	}
	c, err := s.repo.FindByID(ctx, id)
	if err != nil {
		return SupportSession{}, err
	}
	if c.Status != "active" {
		return SupportSession{}, apierr.Conflict("Центр заблокирован: вход в режим поддержки недоступен")
	}
	now := time.Now().UTC()
	expires := now.Add(SupportSessionTTL)
	err = s.repo.DB().WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		if err := tx.Exec(`INSERT INTO support_sessions (user_id, center_id, reason, created_at, expires_at) VALUES (?, ?, ?, ?, ?)`,
			actor.UID, c.ID, reason, now, expires).Error; err != nil {
			return fmt.Errorf("centers: сессия поддержки: %w", err)
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor:      actor,
			Action:     "support.entered",
			EntityType: "center",
			EntityID:   itoa(c.ID),
			EntityName: c.Name,
			Reason:     reason,
		})
	})
	if err != nil {
		return SupportSession{}, err
	}
	return SupportSession{OK: true, CenterID: c.ID, Center: c.Name, ExpiresAt: expires}, nil
}

func statusLabel(status string) string {
	if status == "blocked" {
		return "заблокирован"
	}
	return "активен"
}

// DTOByID возвращает centerDto одного центра (используется finance.get).
func (s *Service) DTOByID(ctx context.Context, id int64) (DTO, error) {
	return s.byID(ctx, id)
}

// DTOByIDTx строит centerDto через соединение транзакции — ответ отражает
// изменения, сделанные в этой же транзакции (баланс, тариф) до коммита.
func (s *Service) DTOByIDTx(ctx context.Context, tx *gorm.DB, id int64) (DTO, error) {
	row, err := s.repo.RowByIDTx(ctx, tx, id)
	if err != nil {
		return DTO{}, err
	}
	dto := toDTO(*row)
	pc, err := s.repo.PendingPlanChangeForTx(ctx, tx, id)
	if err != nil {
		return DTO{}, err
	}
	dto.PendingChange = pc
	if dto.SMSBalance, err = s.repo.SMSBalanceFor(ctx, tx, id); err != nil {
		return DTO{}, err
	}
	return dto, nil
}

func (s *Service) byID(ctx context.Context, id int64) (DTO, error) {
	row, err := s.repo.RowByID(ctx, id)
	if err != nil {
		return DTO{}, err
	}
	dto := toDTO(*row)
	pc, err := s.repo.PendingPlanChangeFor(ctx, id)
	if err != nil {
		return DTO{}, err
	}
	dto.PendingChange = pc
	if dto.SMSBalance, err = s.repo.SMSBalanceFor(ctx, s.repo.DB(), id); err != nil {
		return DTO{}, err
	}
	return dto, nil
}
