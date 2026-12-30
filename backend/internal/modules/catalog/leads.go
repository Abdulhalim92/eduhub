package catalog

import (
	"context"
	"slices"
	"strconv"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// leadFlow — допустимые действия над заявкой: из каких статусов и в какой (BR-056).
var leadFlow = map[string]struct {
	from []string
	to   string
}{
	"contact": {[]string{LeadNew}, LeadContacted},
	"trial":   {[]string{LeadNew, LeadContacted, LeadNoShow}, LeadTrialBooked},
	"came":    {[]string{LeadTrialBooked}, LeadCame},
	"no_show": {[]string{LeadTrialBooked}, LeadNoShow},
	"enroll":  {[]string{LeadCame}, LeadEnrolled},
	"decline": {[]string{LeadNew, LeadContacted, LeadTrialBooked, LeadCame, LeadNoShow}, LeadLost},
}

// newLead — входные данные обращения из любого источника.
type newLead struct {
	tenantID   int64
	groupID    *int64
	name       string
	parentName string
	phone      string
	source     string
	note       string
	accountID  *int64
	trialDate  *time.Time
}

func cleanName(v string) string { return strings.Join(strings.Fields(v), " ") }

// leadKey — ключ дубля: телефон родителя и имя ребёнка без учёта регистра и пробелов.
func leadKey(tenantID int64, phone, name string) string {
	return "lead:" + strconv.FormatInt(tenantID, 10) + ":" + phone + ":" + strings.ToLower(cleanName(name))
}

// parseTrialDate — дата пробного не раньше сегодняшней по Душанбе.
func parseTrialDate(v string) (*time.Time, error) {
	d, err := time.Parse("2006-01-02", v)
	if err != nil {
		return nil, apierr.Field("Укажите дату пробного урока", "trialDate", "Формат ГГГГ-ММ-ДД")
	}
	now := time.Now().In(clock.Dushanbe())
	today := time.Date(now.Year(), now.Month(), now.Day(), 0, 0, 0, 0, time.UTC)
	if d.Before(today) {
		return nil, apierr.Field("Дата пробного урока уже прошла", "trialDate", "Не раньше сегодняшней")
	}
	return &d, nil
}

// checkGroup — активная группа центра в области роли (администратор — свой филиал).
func (s *Service) checkGroup(ctx context.Context, tx *gorm.DB, tenantID, groupID int64) error {
	ok, err := s.repo.ActiveGroupInScope(ctx, tx, tenantID, access.BranchFilter(ctx), groupID)
	if err != nil {
		return err
	}
	if !ok {
		return apierr.Field("Группа не найдена в этом центре", "groupId", "Выберите активную группу")
	}
	return nil
}

// upsert создаёт заявку или объединяет обращение с открытой заявкой того же ребёнка (BR-056). Дубли
// сериализуются транзакционной блокировкой по ключу дубля. booked — новая заявка или объединённая получает
// статус «Записан на пробный» (ручной ввод с группой и датой). Возвращает заявку и признак объединения.
func (s *Service) upsert(ctx context.Context, tx *gorm.DB, in newLead, booked bool) (*Lead, bool, error) {
	if err := s.repo.LockLeadKey(ctx, tx, leadKey(in.tenantID, in.phone, in.name)); err != nil {
		return nil, false, err
	}
	l, found, err := s.repo.OpenDuplicate(ctx, tx, in.tenantID, in.phone, strings.ToLower(in.name))
	if err != nil {
		return nil, false, err
	}
	now := time.Now().UTC()
	if !found {
		l = Lead{TenantID: in.tenantID, GroupID: in.groupID, Name: in.name, ParentName: in.parentName, Phone: in.phone, Source: in.source,
			Note: in.note, Status: LeadNew, AccountID: in.accountID, Requests: 1, CreatedAt: now, UpdatedAt: now}
		if booked {
			l.Status, l.TrialDate = LeadTrialBooked, in.trialDate
		}
		if err := s.repo.CreateLead(ctx, tx, &l); err != nil {
			return nil, false, err
		}
		return &l, false, nil
	}
	l.Requests++
	if in.note != "" && !strings.Contains(l.Note, in.note) {
		l.Note = strings.TrimSpace(l.Note + "\n" + in.note)
	}
	if l.GroupID == nil || booked {
		if in.groupID != nil {
			l.GroupID = in.groupID
		}
	}
	if l.ParentName == "" {
		l.ParentName = in.parentName
	}
	if l.AccountID == nil {
		l.AccountID = in.accountID
	}
	if booked && slices.Contains(leadFlow["trial"].from, l.Status) {
		l.Status, l.TrialDate = LeadTrialBooked, in.trialDate
	}
	l.UpdatedAt = now
	if err := s.repo.SaveLead(ctx, tx, &l); err != nil {
		return nil, false, err
	}
	return &l, true, nil
}

func (s *Service) logCreated(ctx context.Context, tx *gorm.DB, actor audit.Actor, centerName string, l *Lead, merged bool) error {
	action := "lead.created"
	if merged {
		action = "lead.merged"
	}
	// Телефон и имя — персональные данные, в аудит не кладём (security.md); фиксируем факт и источник.
	return s.audit.Log(ctx, tx, audit.Event{
		Actor: actor, Action: action, EntityType: "center", EntityID: strconv.FormatInt(l.TenantID, 10), EntityName: centerName,
		After:  map[string]any{"lead": l.ID, "source": l.Source, "status": l.Status, "requests": l.Requests},
		Reason: "Заявка на пробный урок: " + leadSourceLabels[l.Source],
	})
}

// publishedCenter — центр активен и опубликован в каталоге (заявки из каталога и приложения).
func (s *Service) publishedCenter(ctx context.Context, tx *gorm.DB, tenantID int64) (*CenterPublic, error) {
	center, err := s.repo.CenterForLead(ctx, tx, tenantID)
	if err != nil {
		return nil, err
	}
	if center.Status != "active" {
		return nil, apierr.Conflict("Центр недоступен")
	}
	if center.Published == 0 {
		return nil, apierr.Conflict("Центр не опубликован в каталоге")
	}
	return center, nil
}

func (s *Service) groupInCenter(ctx context.Context, tx *gorm.DB, tenantID int64, groupID *int64) error {
	if groupID == nil {
		return nil
	}
	if ok, err := s.repo.GroupInCenter(ctx, tx, tenantID, *groupID); err != nil {
		return err
	} else if !ok {
		return apierr.Field("Группа не найдена в этом центре", "groupId", "Неизвестная группа")
	}
	return nil
}

// CreateLead принимает публичную заявку из каталога (без аккаунта, CTR-CRM-010).
func (s *Service) CreateLead(ctx context.Context, in CreateLeadInput) (LeadDTO, error) {
	name := cleanName(in.Name)
	phone := normalizePhone(in.Phone)
	if name == "" {
		return LeadDTO{}, apierr.Field("Укажите имя", "name", "Имя обязательно")
	}
	if phone == "" {
		return LeadDTO{}, apierr.Field("Укажите номер телефона", "phone", "Телефон обязателен")
	}
	var out LeadDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		center, err := s.publishedCenter(ctx, tx, in.TenantID)
		if err != nil {
			return err
		}
		if err := s.groupInCenter(ctx, tx, in.TenantID, in.GroupID); err != nil {
			return err
		}
		l, merged, err := s.upsert(ctx, tx, newLead{tenantID: in.TenantID, groupID: in.GroupID, name: name, parentName: cleanName(in.ParentName),
			phone: phone, source: SourceCatalog, note: strings.TrimSpace(in.Note)}, false)
		if err != nil {
			return err
		}
		if err := s.logCreated(ctx, tx, audit.Actor{Name: "Каталог", Role: "public"}, center.Name, l, merged); err != nil {
			return err
		}
		out = leadToDTO(l)
		return nil
	})
	return out, err
}

// CreateManualLead — администратор вводит обращение (звонок, визит, соцсети); с группой и датой пробного заявка
// сразу «Записан на пробный» (BR-056). Центр не обязан быть опубликован.
func (s *Service) CreateManualLead(ctx context.Context, actor audit.Actor, tenantID int64, in ManualLeadInput) (LeadDTO, error) {
	fields := map[string]string{}
	name, phone := cleanName(in.Name), normalizePhone(in.Phone)
	if n := len([]rune(name)); n < 2 || n > 100 {
		fields["name"] = "Имя ребёнка — от 2 до 100 символов"
	}
	if len(phone) < 10 {
		fields["phone"] = "Укажите телефон родителя"
	}
	if in.Source != SourceCall && in.Source != SourceVisit && in.Source != SourceSocial {
		fields["source"] = "Источник: звонок, визит или соцсети"
	}
	var trial *time.Time
	if in.TrialDate != "" {
		d, err := parseTrialDate(in.TrialDate)
		if err != nil {
			return LeadDTO{}, err
		}
		trial = d
		if in.GroupID == nil {
			fields["groupId"] = "Для записи на пробный выберите группу"
		}
	}
	if len(fields) > 0 {
		return LeadDTO{}, apierr.Validation("Проверьте данные заявки", fields)
	}
	var out LeadDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		name0, status, found, err := s.repo.Center(ctx, tx, tenantID)
		if err != nil {
			return err
		}
		if !found {
			return apierr.NotFound("Центр не найден")
		}
		if status != "active" {
			return apierr.Conflict("Центр заблокирован")
		}
		if in.GroupID != nil {
			if err := s.checkGroup(ctx, tx, tenantID, *in.GroupID); err != nil {
				return err
			}
		}
		l, merged, err := s.upsert(ctx, tx, newLead{tenantID: tenantID, groupID: in.GroupID, name: name, parentName: cleanName(in.ParentName),
			phone: phone, source: in.Source, note: strings.TrimSpace(in.Note), trialDate: trial}, trial != nil)
		if err != nil {
			return err
		}
		if err := s.logCreated(ctx, tx, actor, name0, l, merged); err != nil {
			return err
		}
		out = leadToDTO(l)
		return nil
	})
	return out, err
}

// CreateAppRequest — заявка родителя из Web-приложения (LRN-CAT-010): телефон и имя родителя — из аккаунта.
func (s *Service) CreateAppRequest(ctx context.Context, accountID int64, in AppRequestInput) (MyRequestDTO, error) {
	child := cleanName(in.ChildName)
	if n := len([]rune(child)); n < 2 || n > 100 {
		return MyRequestDTO{}, apierr.Field("Укажите имя ребёнка", "childName", "От 2 до 100 символов")
	}
	if len([]rune(in.Note)) > 500 {
		return MyRequestDTO{}, apierr.Field("Комментарий — до 500 символов", "note", "Слишком длинный")
	}
	var id int64
	err := s.db.Transaction(func(tx *gorm.DB) error {
		acc, err := s.repo.AccountContact(ctx, tx, accountID)
		if err != nil {
			return err
		}
		if acc.Phone == "" {
			return apierr.New(apierr.CodeForbidden, "Заявка доступна при входе по номеру телефона")
		}
		center, err := s.publishedCenter(ctx, tx, in.CenterID)
		if err != nil {
			return err
		}
		if err := s.groupInCenter(ctx, tx, in.CenterID, in.GroupID); err != nil {
			return err
		}
		acct := accountID
		l, merged, err := s.upsert(ctx, tx, newLead{tenantID: in.CenterID, groupID: in.GroupID, name: child, parentName: cleanName(acc.Name),
			phone: acc.Phone, source: SourceApp, note: strings.TrimSpace(in.Note), accountID: &acct}, false)
		if err != nil {
			return err
		}
		id = l.ID
		return s.logCreated(ctx, tx, audit.Actor{Name: "Приложение", Role: "parent"}, center.Name, l, merged)
	})
	if err != nil {
		return MyRequestDTO{}, err
	}
	row, err := s.repo.MyRequest(ctx, id)
	if err != nil {
		return MyRequestDTO{}, err
	}
	if row == nil {
		return MyRequestDTO{}, apierr.NotFound("Заявка не найдена")
	}
	return myRequestToDTO(*row), nil
}

// MyRequests — заявки родителя: оставленные из приложения и с телефоном его аккаунта.
func (s *Service) MyRequests(ctx context.Context, accountID int64) ([]MyRequestDTO, error) {
	rows, err := s.repo.MyRequests(ctx, accountID)
	if err != nil {
		return nil, err
	}
	out := make([]MyRequestDTO, 0, len(rows))
	for _, r := range rows {
		out = append(out, myRequestToDTO(r))
	}
	return out, nil
}

// Leads возвращает заявки центра (для администратора).
func (s *Service) Leads(ctx context.Context, tenantID int64, status string) ([]LeadDTO, error) {
	leads, err := s.repo.Leads(ctx, tenantID, access.BranchFilter(ctx), status)
	if err != nil {
		return nil, err
	}
	out := make([]LeadDTO, 0, len(leads))
	for i := range leads {
		out = append(out, leadToDTO(&leads[i]))
	}
	return out, nil
}

// Transition выполняет действие над заявкой по воронке BR-056 с записью в аудит.
func (s *Service) Transition(ctx context.Context, actor audit.Actor, tenantID, leadID int64, action string, in LeadActionInput) (LeadDTO, error) {
	flow, ok := leadFlow[action]
	if !ok {
		return LeadDTO{}, apierr.Field("Неизвестное действие", "action", "contact, trial, came, no_show, enroll или decline")
	}
	reason := strings.TrimSpace(in.Reason)
	if action == "decline" {
		if n := len([]rune(reason)); n < 2 || n > 300 {
			return LeadDTO{}, apierr.Field("Укажите причину отказа", "reason", "От 2 до 300 символов")
		}
	}
	var out LeadDTO
	err := s.db.Transaction(func(tx *gorm.DB) error {
		name, _, found, err := s.repo.Center(ctx, tx, tenantID)
		if err != nil {
			return err
		}
		if !found {
			return apierr.NotFound("Центр не найден")
		}
		if err := s.repo.LockLead(ctx, tx, tenantID, leadID); err != nil {
			return err
		}
		l, err := s.repo.FindLead(ctx, tx, tenantID, access.BranchFilter(ctx), leadID)
		if err != nil {
			return err
		}
		if l.Status == LeadEnrolled || l.Status == LeadLost {
			return apierr.Conflict("Заявка уже в конечном статусе")
		}
		if !slices.Contains(flow.from, l.Status) {
			return apierr.Conflict("Из статуса «" + leadStatusLabels[l.Status] + "» это действие недоступно")
		}
		switch action {
		case "trial":
			group := l.GroupID
			if in.GroupID != nil {
				group = in.GroupID
			}
			if group == nil {
				return apierr.Field("Выберите группу для пробного урока", "groupId", "Группа обязательна")
			}
			if err := s.checkGroup(ctx, tx, tenantID, *group); err != nil {
				return err
			}
			if in.TrialDate == "" {
				return apierr.Field("Укажите дату пробного урока", "trialDate", "Дата обязательна")
			}
			d, err := parseTrialDate(in.TrialDate)
			if err != nil {
				return err
			}
			l.GroupID, l.TrialDate = group, d
		case "decline":
			l.LostReason = reason
		case "enroll":
			// Зачисление создаёт ученика и аккаунт родителя (CTR-CRM-010): lead.name — ученик,
			// lead.parent_name — родитель, lead.phone — телефон родителя; аккаунт дедуплицируется по телефону.
			// Гейтится модулем CRM тарифа.
			studentID, err := s.enroll(ctx, tx, tenantID, l)
			if err != nil {
				return err
			}
			l.StudentID = &studentID
		}
		before := l.Status
		l.Status = flow.to
		l.UpdatedAt = time.Now().UTC()
		if err := s.repo.SaveLead(ctx, tx, l); err != nil {
			return err
		}
		if err := s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "lead." + action, EntityType: "center", EntityID: strconv.FormatInt(tenantID, 10), EntityName: name,
			Before: map[string]any{"status": before}, After: map[string]any{"lead": l.ID, "status": l.Status, "group": l.GroupID, "trialDate": in.TrialDate},
			Reason: firstNonEmpty(reason, "Заявка: "+leadStatusLabels[l.Status]),
		}); err != nil {
			return err
		}
		out = leadToDTO(l)
		return nil
	})
	return out, err
}

func firstNonEmpty(a, b string) string {
	if a != "" {
		return a
	}
	return b
}

func (s *Service) enroll(ctx context.Context, tx *gorm.DB, tenantID int64, l *Lead) (int64, error) {
	if on, err := s.repo.ModuleCRMEnabled(ctx, tx, tenantID); err != nil {
		return 0, err
	} else if !on {
		return 0, apierr.New(apierr.CodeForbidden, "Модуль CRM не подключён тарифом")
	}
	if strings.TrimSpace(l.Phone) == "" {
		return 0, apierr.Field("Для зачисления нужен телефон родителя", "phone", "Телефон обязателен")
	}
	studentID, err := s.repo.CreateStudent(ctx, tx, tenantID, l.Name, l.GroupID)
	if err != nil {
		return 0, err
	}
	accountID, err := s.repo.FindOrCreateAccount(ctx, tx, l.Phone, l.ParentName)
	if err != nil {
		return 0, err
	}
	if err := s.repo.EnsureParentMembership(ctx, tx, accountID, tenantID); err != nil {
		return 0, err
	}
	if err := s.repo.CreateGuardian(ctx, tx, tenantID, studentID, accountID); err != nil {
		return 0, err
	}
	return studentID, nil
}

// normalizePhone приводит номер к E.164 (регион по умолчанию +992).
func normalizePhone(raw string) string {
	var digits strings.Builder
	for _, r := range raw {
		if r >= '0' && r <= '9' {
			digits.WriteRune(r)
		}
	}
	d := digits.String()
	switch {
	case d == "":
		return ""
	case len(d) == 9:
		return "+992" + d
	case strings.HasPrefix(d, "0") && len(d) == 10:
		return "+992" + d[1:]
	default:
		return "+" + d
	}
}
