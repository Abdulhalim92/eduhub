package documents

import (
	"context"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/line/eduhub-backend/internal/access"
	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/clock"
	"github.com/line/eduhub-backend/internal/pdfdoc"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
	"gorm.io/gorm"
)

// PlatformName — исполнитель в счетах и актах платформы.
const PlatformName = "Платформа «Линия»"

var errNoCenter = apierr.NotFound("Центр не найден")

// Guardians — проверка опеки (реализует identity.Repository): центр ребёнка при активной опеке аккаунта.
type Guardians interface {
	ChildCenter(ctx context.Context, accountID, studentID int64) (int64, bool, error)
}

// Service строит нефискальные PDF-документы (BR-061) и хранит шаблон договора центра.
type Service struct {
	repo      *Repository
	guardians Guardians
	audit     *audit.Recorder
	clock     func() time.Time
}

// NewService создаёт сервис документов.
func NewService(repo *Repository, guardians Guardians, rec *audit.Recorder) *Service {
	return &Service{repo: repo, guardians: guardians, audit: rec, clock: func() time.Time { return time.Now().UTC() }}
}

func day(t time.Time) string { return t.In(clock.Dushanbe()).Format("02.01.2006") }

func somoni(m money.Somoni) string { return m.String() + " сомони" }

var methodNames = map[string]string{
	"cash": "Наличные", "pos": "POS-терминал", "card": "Карта", "p2p": "Перевод на карту",
	"acq": "Онлайн-оплата", "points": "Баллы", "wallet": "Электронный кошелёк", "bank": "Банковский перевод",
}

func methodName(m string) string {
	if n, ok := methodNames[m]; ok {
		return n
	}
	return m
}

// CenterReceipt — квитанция об оплате для сотрудника центра (владелец, администратор и кассир своего филиала).
func (s *Service) CenterReceipt(ctx context.Context, centerID, paymentID int64) ([]byte, error) {
	return s.receipt(ctx, centerID, 0, paymentID, access.BranchFilter(ctx))
}

// StudentReceipt — квитанция ученика по своему платежу.
func (s *Service) StudentReceipt(ctx context.Context, centerID, studentID, paymentID int64) ([]byte, error) {
	return s.receipt(ctx, centerID, studentID, paymentID, nil)
}

// ParentReceipt — квитанция по платежу ребёнка с активной опекой.
func (s *Service) ParentReceipt(ctx context.Context, accountID, studentID, paymentID int64) ([]byte, error) {
	center, err := s.childCenter(ctx, accountID, studentID)
	if err != nil {
		return nil, err
	}
	return s.receipt(ctx, center, studentID, paymentID, nil)
}

func (s *Service) childCenter(ctx context.Context, accountID, studentID int64) (int64, error) {
	center, ok, err := s.guardians.ChildCenter(ctx, accountID, studentID)
	if err != nil {
		return 0, err
	}
	if !ok {
		return 0, apierr.NotFound("Ребёнок не найден")
	}
	return center, nil
}

func (s *Service) receipt(ctx context.Context, centerID, studentID, paymentID int64, branch *int64) ([]byte, error) {
	p, err := s.repo.Receipt(ctx, centerID, studentID, paymentID, branch)
	if err != nil {
		return nil, err
	}
	if p == nil {
		return nil, apierr.NotFound("Платёж не найден")
	}
	fields := []pdfdoc.Field{
		{Label: "Ученик", Value: p.StudentName},
	}
	if p.GroupName != "" {
		fields = append(fields, pdfdoc.Field{Label: "Группа", Value: p.GroupName})
	}
	fields = append(fields, pdfdoc.Field{Label: "Назначение", Value: p.Purpose})
	if p.Lessons > 0 {
		fields = append(fields, pdfdoc.Field{Label: "Занятий", Value: strconv.Itoa(p.Lessons)})
	}
	fields = append(fields, pdfdoc.Field{Label: "Сумма", Value: somoni(p.Amount)})
	if p.Discount.Dirams() != 0 {
		fields = append(fields, pdfdoc.Field{Label: "Скидка", Value: somoni(p.Discount)})
	}
	fields = append(fields,
		pdfdoc.Field{Label: "К оплате", Value: somoni(p.Final)},
		pdfdoc.Field{Label: "Способ оплаты", Value: methodName(p.Method)},
	)
	if p.CardLast4 != "" {
		fields = append(fields, pdfdoc.Field{Label: "Карта", Value: "•••• " + p.CardLast4})
	}
	if p.TxNo != "" {
		fields = append(fields, pdfdoc.Field{Label: "Номер транзакции", Value: p.TxNo})
	}
	if p.CashierName != "" {
		fields = append(fields, pdfdoc.Field{Label: "Принял", Value: p.CashierName})
	}
	if p.Status == "refunded" {
		v := "Да"
		if p.RefundedAt != nil {
			v = day(*p.RefundedAt)
		}
		if p.RefundReason != "" {
			v += ", " + p.RefundReason
		}
		fields = append(fields, pdfdoc.Field{Label: "Возврат", Value: v})
	}
	return pdfdoc.Render(pdfdoc.Doc{
		Issuer:   centerLine(p.CenterName, p.CenterCity, p.CenterPhone),
		Title:    "Квитанция об оплате № " + p.ReceiptNo,
		Subtitle: "от " + day(p.CreatedAt),
		Fields:   fields,
		Paragraphs: []string{"Квитанция подтверждает приём оплаты учебным центром. Документ не является " +
			"фискальным чеком."},
		Signatures: []string{"Подпись принявшего"},
	})
}

func centerLine(name, city, phone string) string {
	parts := []string{name}
	for _, p := range []string{city, phone} {
		if strings.TrimSpace(p) != "" {
			parts = append(parts, p)
		}
	}
	return strings.Join(parts, " · ")
}

// Invoice — счёт платформы центру; centerID nil — SuperAdmin (любой центр), иначе только свой счёт.
func (s *Service) Invoice(ctx context.Context, centerID *int64, id string) ([]byte, error) {
	inv, err := s.invoice(ctx, centerID, id)
	if err != nil {
		return nil, err
	}
	fields := []pdfdoc.Field{
		{Label: "Плательщик", Value: inv.CenterName},
		{Label: "Владелец", Value: inv.CenterOwner},
		{Label: "Назначение", Value: inv.Purpose},
		{Label: "Сумма", Value: somoni(inv.Amount)},
		{Label: "Статус", Value: invoiceStatus(inv.Status)},
	}
	if inv.DueAt != nil {
		fields = append(fields, pdfdoc.Field{Label: "Оплатить до", Value: day(*inv.DueAt)})
	}
	if inv.PaidAt != nil {
		fields = append(fields, pdfdoc.Field{Label: "Оплачен", Value: day(*inv.PaidAt)})
	}
	return pdfdoc.Render(pdfdoc.Doc{
		Issuer: PlatformName, Title: "Счёт № " + inv.ID, Subtitle: "от " + day(inv.IssuedAt), Fields: fields,
		Table: &pdfdoc.Table{
			Headers: []string{"Услуга", "Сумма"}, Widths: []float64{0.72, 0.28},
			Rows:  [][]string{{inv.Purpose, somoni(inv.Amount)}},
			Total: []string{"Итого", somoni(inv.Amount)},
		},
	})
}

// Act — акт оказанных услуг по оплаченному счёту; неоплаченный счёт — CONFLICT.
func (s *Service) Act(ctx context.Context, centerID *int64, id string) ([]byte, error) {
	inv, err := s.invoice(ctx, centerID, id)
	if err != nil {
		return nil, err
	}
	if inv.Status != "paid" || inv.PaidAt == nil {
		return nil, apierr.Conflict("Акт формируется только по оплаченному счёту")
	}
	return pdfdoc.Render(pdfdoc.Doc{
		Issuer: PlatformName, Title: "Акт оказанных услуг по счёту № " + inv.ID, Subtitle: "от " + day(*inv.PaidAt),
		Fields: []pdfdoc.Field{
			{Label: "Исполнитель", Value: PlatformName},
			{Label: "Заказчик", Value: inv.CenterName},
		},
		Table: &pdfdoc.Table{
			Headers: []string{"Услуга", "Сумма"}, Widths: []float64{0.72, 0.28},
			Rows:  [][]string{{inv.Purpose, somoni(inv.Amount)}},
			Total: []string{"Итого", somoni(inv.Amount)},
		},
		Paragraphs: []string{"Услуги оказаны в полном объёме и в срок. Заказчик претензий по объёму, " +
			"качеству и срокам оказания услуг не имеет."},
		Signatures: []string{"Исполнитель", "Заказчик"},
	})
}

func (s *Service) invoice(ctx context.Context, centerID *int64, id string) (*invoiceRow, error) {
	inv, err := s.repo.Invoice(ctx, centerID, strings.TrimSpace(id))
	if err != nil {
		return nil, err
	}
	if inv == nil {
		return nil, apierr.NotFound("Счёт не найден")
	}
	return inv, nil
}

func invoiceStatus(st string) string {
	switch st {
	case "paid":
		return "Оплачен"
	case "pending":
		return "Ожидает оплаты"
	case "cancelled":
		return "Отменён"
	case "trial":
		return "Пробный период"
	}
	return st
}

// TeacherStatement — справка о выплатах преподавателю за период (сам преподаватель).
func (s *Service) TeacherStatement(ctx context.Context, centerID, staffID int64, p Period) ([]byte, error) {
	return s.statement(ctx, centerID, staffID, p)
}

// CenterStatement — справка о выплатах преподавателю своего центра (владелец).
func (s *Service) CenterStatement(ctx context.Context, centerID, staffID int64, p Period) ([]byte, error) {
	return s.statement(ctx, centerID, staffID, p)
}

func (s *Service) statement(ctx context.Context, centerID, staffID int64, p Period) ([]byte, error) {
	since, until, err := parsePeriod(p)
	if err != nil {
		return nil, err
	}
	t, err := s.repo.Teacher(ctx, centerID, staffID)
	if err != nil {
		return nil, err
	}
	if t == nil {
		return nil, apierr.NotFound("Преподаватель не найден")
	}
	rows, err := s.repo.Payouts(ctx, centerID, staffID, since, until)
	if err != nil {
		return nil, err
	}
	var total money.Somoni
	table := &pdfdoc.Table{Headers: []string{"Дата выплаты", "За период", "Способ", "Выплатил", "Сумма"},
		Widths: []float64{0.17, 0.15, 0.2, 0.26, 0.22}}
	for _, r := range rows {
		total = total.Add(r.Amount)
		table.Rows = append(table.Rows, []string{day(r.PaidAt), r.Period.Format("01.2006"), methodName(r.Method), r.PaidBy, somoni(r.Amount)})
	}
	table.Total = []string{"Итого", "", "", "", somoni(total)}
	period := "за всё время"
	switch {
	case p.From != "" && p.To != "":
		period = "с " + dot(p.From) + " по " + dot(p.To)
	case p.From != "":
		period = "с " + dot(p.From)
	case p.To != "":
		period = "по " + dot(p.To)
	}
	paras := []string{}
	if len(rows) == 0 {
		paras = append(paras, "За указанный период выплат не было.")
	}
	return pdfdoc.Render(pdfdoc.Doc{
		Issuer: t.CenterName, Title: "Справка о выплатах преподавателю", Subtitle: "выдана " + day(s.clock()),
		Fields:     []pdfdoc.Field{{Label: "Преподаватель", Value: t.Name}, {Label: "Период", Value: period}, {Label: "Выплачено", Value: somoni(total)}},
		Table:      table,
		Paragraphs: paras,
		Signatures: []string{"Руководитель центра"},
	})
}

// dot переводит YYYY-MM-DD в ДД.ММ.ГГГГ (дата уже проверена).
func dot(d string) string {
	t, err := time.Parse("2006-01-02", d)
	if err != nil {
		return d
	}
	return t.Format("02.01.2006")
}

func parsePeriod(p Period) (since, until *time.Time, err error) {
	fields := map[string]string{}
	if p.From != "" {
		d, e := time.ParseInLocation("2006-01-02", p.From, clock.Dushanbe())
		if e != nil {
			fields["from"] = "Дата в формате ГГГГ-ММ-ДД"
		} else {
			since = &d
		}
	}
	if p.To != "" {
		d, e := time.ParseInLocation("2006-01-02", p.To, clock.Dushanbe())
		if e != nil {
			fields["to"] = "Дата в формате ГГГГ-ММ-ДД"
		} else {
			u := d.AddDate(0, 0, 1)
			until = &u
		}
	}
	if len(fields) == 0 && since != nil && until != nil && !since.Before(*until) {
		fields["to"] = "Конец периода раньше начала"
	}
	if len(fields) > 0 {
		return nil, nil, apierr.Validation("Проверьте период", fields)
	}
	return since, until, nil
}

// Placeholders — поля шаблона договора.
var Placeholders = []string{"{ребёнок}", "{родитель}", "{группа}", "{цена}", "{дата}"}

// FillContract подставляет значения в шаблон договора; неизвестные поля остаются как есть.
func FillContract(tpl string, v ContractVars) string {
	return strings.NewReplacer(
		"{ребёнок}", v.Child, "{родитель}", v.Parent, "{группа}", v.Group, "{цена}", v.Price, "{дата}", v.Date,
	).Replace(tpl)
}

// ContractTemplate — шаблон договора центра.
func (s *Service) ContractTemplate(ctx context.Context, centerID int64) (ContractTemplateDTO, error) {
	text, _, err := s.repo.ContractTemplate(ctx, s.repo.DB(), centerID)
	if err != nil {
		return ContractTemplateDTO{}, err
	}
	return ContractTemplateDTO{Text: text, Placeholders: Placeholders}, nil
}

// SetContractTemplate сохраняет шаблон договора центра (владелец); пустой текст отключает договор. Пишет аудит.
func (s *Service) SetContractTemplate(ctx context.Context, actor audit.Actor, centerID int64, text string) (ContractTemplateDTO, error) {
	text = strings.TrimSpace(text)
	if utf8.RuneCountInString(text) > ContractMaxLen {
		return ContractTemplateDTO{}, apierr.Field("Текст договора слишком длинный", "text", "Не больше 20000 символов")
	}
	err := s.repo.DB().Transaction(func(tx *gorm.DB) error {
		before, name, err := s.repo.ContractTemplate(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if before == text {
			return nil
		}
		if err := s.repo.SetContractTemplate(ctx, tx, centerID, text); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "center.contract_template_changed", EntityType: "center",
			EntityID: strconv.FormatInt(centerID, 10), EntityName: name,
			Before: map[string]any{"length": utf8.RuneCountInString(before)}, After: map[string]any{"length": utf8.RuneCountInString(text)},
			Reason: "Шаблон договора с родителем",
		})
	})
	if err != nil {
		return ContractTemplateDTO{}, err
	}
	return ContractTemplateDTO{Text: text, Placeholders: Placeholders}, nil
}

// ParentContract — договор центра с родителем по шаблону центра; шаблона нет — CONFLICT.
func (s *Service) ParentContract(ctx context.Context, accountID, studentID int64) ([]byte, error) {
	center, err := s.childCenter(ctx, accountID, studentID)
	if err != nil {
		return nil, err
	}
	ch, err := s.repo.Child(ctx, center, studentID)
	if err != nil {
		return nil, err
	}
	if ch == nil {
		return nil, apierr.NotFound("Ребёнок не найден")
	}
	if strings.TrimSpace(ch.Template) == "" {
		return nil, apierr.Conflict("Центр ещё не добавил текст договора")
	}
	parent, err := s.repo.AccountName(ctx, accountID)
	if err != nil {
		return nil, err
	}
	v := ContractVars{Child: ch.Name, Parent: orDash(parent), Group: "—", Price: "—", Date: day(s.clock())}
	if ch.GroupName != nil {
		v.Group = *ch.GroupName
	}
	if ch.Price != nil {
		v.Price = somoni(*ch.Price)
	}
	return pdfdoc.Render(pdfdoc.Doc{
		Issuer: ch.CenterName, Title: "Договор на оказание образовательных услуг", Subtitle: "от " + v.Date,
		Paragraphs: []string{FillContract(ch.Template, v)},
		Signatures: []string{"Учебный центр", "Законный представитель"},
	})
}

func orDash(s string) string {
	if strings.TrimSpace(s) == "" {
		return "—"
	}
	return s
}
