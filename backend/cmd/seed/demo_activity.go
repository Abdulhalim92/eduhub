// Действия пользователей поверх демо-данных центра 1: аудитории, исключения расписания, приглашения,
// заказы наград, истории уроков, онлайн-оплата, заявки на пополнение и настройки.

package main

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"log/slog"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/config"
	"github.com/line/eduhub-backend/internal/idempotency"
	"github.com/line/eduhub-backend/internal/modules/acquiring"
	"github.com/line/eduhub-backend/internal/modules/billing"
	"github.com/line/eduhub-backend/internal/modules/cashier"
	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/integrations"
	"github.com/line/eduhub-backend/internal/modules/invites"
	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/internal/modules/marketplace"
	"github.com/line/eduhub-backend/internal/modules/rewards"
	"github.com/line/eduhub-backend/internal/modules/schedule"
	"github.com/line/eduhub-backend/internal/modules/settings"
	"github.com/line/eduhub-backend/internal/modules/stories"
	"gorm.io/gorm"
)

// activity — сервисы модулей для действий пользователей. Действия идут через сервисы, а не SQL: так
// соблюдаются правила (списание баллов, остатки наград, конфликты расписания) и пишется журнал аудита.
type activity struct {
	ctx context.Context
	db  *gorm.DB
	now time.Time

	owner, platform audit.Actor
	teacherID       int64
	mainBranch      int64
	branch2         int64

	schedule     *schedule.Service
	invites      *invites.Service
	rewards      *rewards.Service
	stories      *stories.Service
	cashier      *cashier.Service
	acquiring    *acquiring.Service
	billing      *billing.Service
	marketplace  *marketplace.Service
	integrations *integrations.Service
	settings     *settings.Service
}

// seedActivity выполняется после seedDemo (данным нужны демо-группы, уроки и аккаунты). В production не
// делает ничего. Признак выполненного наполнения — аудитории центра 1: повторный запуск ничего не меняет.
func seedActivity(ctx context.Context, db *gorm.DB, cfg config.Config) error {
	if cfg.IsProd() {
		return nil
	}
	var rooms int64
	if err := db.WithContext(ctx).Table("rooms").Where("center_id = ?", demoCenterID).Count(&rooms).Error; err != nil {
		return err
	}
	if rooms > 0 {
		slog.Info("activity seed skipped (rooms exist)")
		return nil
	}
	a, err := newActivity(ctx, db, cfg)
	if err != nil || a == nil {
		return err
	}
	steps := []struct {
		name string
		run  func() error
	}{
		{"rooms", a.rooms},
		{"schedule exceptions", a.exceptions},
		{"staff invites", a.staffInvites},
		{"reward orders", a.rewardOrders},
		{"lesson stories", a.lessonStories},
		{"auto coin rules", a.autoCoinRules},
		{"course permissions", a.coursePermissions},
		{"lesson balances", a.lessonBalances},
		{"integrations", a.centerIntegrations},
		{"platform settings", a.platformSettings},
		{"top-up requests", a.topUps},
		{"acquiring intents", a.payIntents},
	}
	for _, s := range steps {
		if err := s.run(); err != nil {
			return fmt.Errorf("activity %s: %w", s.name, err)
		}
	}
	slog.Info("activity seeded", "centerId", demoCenterID)
	return nil
}

func newActivity(ctx context.Context, db *gorm.DB, cfg config.Config) (*activity, error) {
	a := &activity{ctx: ctx, db: db, now: time.Now().UTC(),
		owner:    audit.Actor{Name: demoAdminName, Role: auth.RoleCenterAdmin},
		platform: audit.Actor{Name: "Фаррух Мирзоев", Role: auth.RoleSuperAdmin},
	}
	if err := db.WithContext(ctx).Raw(`SELECT s.id FROM staff s JOIN accounts a ON a.id = s.account_id
		WHERE s.center_id = ? AND a.phone = ?`, demoCenterID, demoTeacherPhone).Scan(&a.teacherID).Error; err != nil {
		return nil, err
	}
	if err := db.WithContext(ctx).Raw("SELECT id FROM branches WHERE center_id = ? AND is_main", demoCenterID).Scan(&a.mainBranch).Error; err != nil {
		return nil, err
	}
	if err := db.WithContext(ctx).Raw("SELECT id FROM branches WHERE center_id = ? AND name = ?", demoCenterID, demoBranch2).Scan(&a.branch2).Error; err != nil {
		return nil, err
	}
	if a.teacherID == 0 || a.mainBranch == 0 || a.branch2 == 0 {
		slog.Info("activity seed skipped (demo center not seeded)")
		return nil, nil
	}
	rec := audit.New()
	idem := idempotency.New(db)
	guardians := identity.NewRepository(db)
	journalSvc := journal.NewService(journal.NewRepository(db), rec)
	a.cashier = cashier.NewService(cashier.NewRepository(db), rec, idem)
	a.schedule = schedule.NewService(schedule.NewRepository(db), journalSvc, rec)
	a.invites = invites.NewService(invites.NewRepository(db), rec)
	a.rewards = rewards.NewService(rewards.NewRepository(db), guardians, a.cashier, rec, idem)
	a.stories = stories.NewService(stories.NewRepository(db), journalSvc)
	a.acquiring = acquiring.NewService(acquiring.NewRepository(db), guardians, a.cashier, idem, rec, cfg.AcquiringKey)
	a.billing = billing.NewService(billing.NewRepository(db), rec, idem)
	a.marketplace = marketplace.NewService(marketplace.NewRepository(db), a.billing, rec)
	a.integrations = integrations.NewService(integrations.NewRepository(db), rec)
	a.settings = settings.NewService(settings.NewRepository(db), rec)
	return a, nil
}

func (a *activity) exec(q string, args ...any) error {
	return a.db.WithContext(a.ctx).Exec(q, args...).Error
}

func (a *activity) scan(dst any, q string, args ...any) error {
	return a.db.WithContext(a.ctx).Raw(q, args...).Scan(dst).Error
}

func (a *activity) groupID(name string) (int64, error) {
	var id int64
	err := a.scan(&id, "SELECT id FROM groups WHERE center_id = ? AND name = ?", demoCenterID, name)
	if err == nil && id == 0 {
		err = fmt.Errorf("группа %q не найдена", name)
	}
	return id, err
}

// accountID — аккаунт по телефону; studentOf — ученик центра 1 с аккаунтом по телефону.
func (a *activity) accountID(phone string) (int64, error) {
	var id int64
	err := a.scan(&id, "SELECT id FROM accounts WHERE phone = ?", phone)
	return id, err
}

func (a *activity) studentOf(phone string) (int64, error) {
	var id int64
	err := a.scan(&id, "SELECT id FROM students WHERE center_id = ? AND phone = ?", demoCenterID, phone)
	return id, err
}

// rooms — аудитории основного филиала и второго филиала (BR-024).
func (a *activity) rooms() error {
	for _, r := range []schedule.RoomRequest{
		{BranchID: a.mainBranch, Name: "Аудитория 101", Capacity: 12},
		{BranchID: a.mainBranch, Name: "Аудитория 102", Capacity: 16},
		{BranchID: a.mainBranch, Name: "Компьютерный класс", Capacity: 10},
		{BranchID: a.branch2, Name: "Кабинет английского", Capacity: 12},
	} {
		if _, err := a.schedule.CreateRoom(a.ctx, a.owner, demoCenterID, r); err != nil {
			return err
		}
	}
	return nil
}

// tryDays — исключение для первого подходящего дня после последнего созданного занятия группы: сервис
// сам проверяет расписание группы, праздники и пересечения, неподходящий день пропускается.
func (a *activity) tryDays(groupID int64, build func(day time.Time) schedule.ExceptionRequest) error {
	var last time.Time
	if err := a.scan(&last, "SELECT COALESCE(max(date), CURRENT_DATE) FROM lessons WHERE group_id = ?", groupID); err != nil {
		return err
	}
	var lastErr error
	for d := 1; d <= 21; d++ {
		_, err := a.schedule.CreateException(a.ctx, a.owner, demoCenterID, build(last.AddDate(0, 0, d)))
		if err == nil {
			return nil
		}
		lastErr = err
	}
	return fmt.Errorf("группа %d: нет подходящего дня: %w", groupID, lastErr)
}

// exceptions — праздники центра, перенос занятия и замена преподавателя.
func (a *activity) exceptions() error {
	groupA, err := a.groupID(demoGroupA)
	if err != nil {
		return err
	}
	groupB, err := a.groupID(demoGroupB)
	if err != nil {
		return err
	}
	// Праздники — в пределах периода действия групп.
	end := a.now.AddDate(0, 0, 85)
	for _, h := range []struct{ from, to time.Time }{
		{time.Date(a.now.Year()+1, 3, 8, 0, 0, 0, 0, time.UTC), time.Date(a.now.Year()+1, 3, 8, 0, 0, 0, 0, time.UTC)},
		{time.Date(a.now.Year()+1, 3, 21, 0, 0, 0, 0, time.UTC), time.Date(a.now.Year()+1, 3, 24, 0, 0, 0, 0, time.UTC)},
	} {
		if h.from.After(end) {
			continue
		}
		reason := "Международный женский день"
		if h.from.Month() == 3 && h.from.Day() == 21 {
			reason = "Навруз"
		}
		if _, err := a.schedule.CreateException(a.ctx, a.owner, demoCenterID, schedule.ExceptionRequest{Kind: schedule.KindHoliday,
			Date: h.from.Format("2006-01-02"), DateTo: h.to.Format("2006-01-02"), Reason: reason}); err != nil {
			return err
		}
	}
	if err := a.tryDays(groupA, func(day time.Time) schedule.ExceptionRequest {
		return schedule.ExceptionRequest{Kind: schedule.KindMove, GroupID: &groupA, Date: day.Format("2006-01-02"),
			DateTo: day.Format("2006-01-02"), NewDate: day.AddDate(0, 0, 1).Format("2006-01-02"), NewStartTime: "19:00",
			Reason: "Аудитория занята на родительском собрании"}
	}); err != nil {
		return err
	}
	// Замена — преподаватель центра без своих групп, чтобы не было пересечения по времени.
	var substitute int64
	if err := a.scan(&substitute, `SELECT s.id FROM staff s WHERE s.center_id = ? AND s.role = 'teacher' AND s.status = 'active'
		AND NOT EXISTS (SELECT 1 FROM groups g WHERE g.teacher_id = s.id) ORDER BY s.id LIMIT 1`, demoCenterID); err != nil || substitute == 0 {
		return err
	}
	return a.tryDays(groupB, func(day time.Time) schedule.ExceptionRequest {
		return schedule.ExceptionRequest{Kind: schedule.KindSubstitute, GroupID: &groupB, Date: day.Format("2006-01-02"),
			DateTo: day.Format("2006-01-02"), SubstituteTeacherID: &substitute, Reason: "Преподаватель на курсах повышения квалификации"}
	})
}

// staffInvites — приглашения в штат: ожидает ответа, принято, отклонено (BR-041).
func (a *activity) staffInvites() error {
	people := []struct{ phone, name string }{
		{"+992900000011", "Сухроб Раджабов"},
		{"+992900000012", "Далер Одинаев"},
		{"+992900000013", "Нилуфар Сафарова"},
	}
	ids := make([]int64, len(people))
	for i, p := range people {
		if err := a.scan(&ids[i], `INSERT INTO accounts (phone, display_name, locale, status) VALUES (?, ?, 'ru', 'active')
			ON CONFLICT (phone) DO UPDATE SET updated_at = now() RETURNING id`, p.phone, p.name); err != nil {
			return err
		}
	}
	if _, err := a.invites.Create(a.ctx, a.owner, demoCenterID, invites.CreateRequest{Phone: people[0].phone, Role: "teacher"}); err != nil {
		return err
	}
	accepted, err := a.invites.Create(a.ctx, a.owner, demoCenterID, invites.CreateRequest{Phone: people[1].phone, Role: "teacher"})
	if err != nil {
		return err
	}
	if _, err := a.invites.Accept(a.ctx, audit.Actor{Name: people[1].name, Role: "teacher", UID: ids[1]}, ids[1], accepted.ID); err != nil {
		return err
	}
	declined, err := a.invites.Create(a.ctx, a.owner, demoCenterID, invites.CreateRequest{Phone: people[2].phone, Role: "cashier", BranchID: &a.branch2})
	if err != nil {
		return err
	}
	return a.invites.Decline(a.ctx, audit.Actor{Name: people[2].name, Role: "cashier", UID: ids[2]}, ids[2], declined.ID)
}

// rewardOrders — недорогие награды и заказы: ждёт выдачи, выдан, отменён (BR-055).
func (a *activity) rewardOrders() error {
	cheap := []struct {
		name, category string
		price, left    int
	}{
		{"Стикерпак центра", "Мерч", 20, 50},
		{"Закладка для книг", "Канцелярия", 25, 40},
		{"Значок с логотипом", "Мерч", 35, 30},
	}
	ids := make([]int64, len(cheap))
	for i, c := range cheap {
		if err := a.scan(&ids[i], `INSERT INTO rewards (center_id, name, category, price, status, remaining, description)
			VALUES (?, ?, ?, ?, 'active', ?, '') RETURNING id`, demoCenterID, c.name, c.category, c.price, c.left); err != nil {
			return err
		}
	}
	student1, err := a.studentOf(demoStudentPhone)
	if err != nil {
		return err
	}
	student2, err := a.studentOf(demoStudent2Phone)
	if err != nil {
		return err
	}
	acc1, err := a.accountID(demoStudentPhone)
	if err != nil {
		return err
	}
	acc2, err := a.accountID(demoStudent2Phone)
	if err != nil {
		return err
	}
	parent, err := a.accountID(demoParentPhone)
	if err != nil {
		return err
	}
	// Ученик заказал сам — ждёт выдачи.
	if _, err := a.rewards.Redeem(a.ctx, audit.Actor{Role: auth.RoleStudent, UID: acc1}, auth.RoleStudent, acc1, demoCenterID, student1, ids[0], "seed-reward-1"); err != nil {
		return err
	}
	// Родитель заказал для ребёнка — администратор выдал.
	issued, err := a.rewards.Redeem(a.ctx, audit.Actor{Role: auth.RoleParent, UID: parent}, auth.RoleParent, parent, 0, student1, ids[1], "seed-reward-2")
	if err != nil {
		return err
	}
	if _, err := a.rewards.Issue(a.ctx, a.owner, demoCenterID, issued.ID); err != nil {
		return err
	}
	// Заказ отменён: баллы и остаток вернулись.
	cancelled, err := a.rewards.Redeem(a.ctx, audit.Actor{Role: auth.RoleStudent, UID: acc2}, auth.RoleStudent, acc2, demoCenterID, student2, ids[2], "seed-reward-3")
	if err != nil {
		return err
	}
	_, err = a.rewards.Cancel(a.ctx, a.owner, demoCenterID, cancelled.ID, "Ученица выбрала другую награду")
	return err
}

// lessonStories — истории трёх последних проведённых уроков групп демо-преподавателя и реакции.
// Истории пишутся с датой урока напрямую: сервис принимает историю только в окне идущего урока (BR-046).
func (a *activity) lessonStories() error {
	texts := []string{
		"Разобрали решение линейных уравнений и задачи на движение. Все справились с самостоятельной, домашнее задание — № 214–218.",
		"Повторили формулы сокращённого умножения, провели мини-тест на 10 минут. Лучший результат в группе — 10 из 10.",
		"Сегодня работали в парах: составляли задачи друг для друга. Ребята были очень активны, спасибо родителям за подготовку!",
	}
	groupA, err := a.groupID(demoGroupA)
	if err != nil {
		return err
	}
	var lessons []struct {
		ID        int64
		Date      time.Time
		StartTime string
	}
	if err := a.scan(&lessons, `SELECT id, date, start_time FROM lessons WHERE group_id = ? AND status = 'conducted'
		ORDER BY date DESC LIMIT 3`, groupA); err != nil {
		return err
	}
	student, err := a.studentOf(demoStudent2Phone)
	if err != nil {
		return err
	}
	studentAcc, err := a.accountID(demoStudent2Phone)
	if err != nil {
		return err
	}
	parent, err := a.accountID(demoParent2Phone)
	if err != nil {
		return err
	}
	for i, l := range lessons {
		at := l.Date.Add(20 * time.Hour) // вечер дня урока по UTC+5
		var storyID int64
		if err := a.scan(&storyID, `INSERT INTO lesson_stories (center_id, lesson_id, group_id, teacher_id, text, created_at, updated_at)
			VALUES (?, ?, ?, ?, ?, ?, ?) RETURNING id`, demoCenterID, l.ID, groupA, a.teacherID, texts[i%len(texts)], at, at); err != nil {
			return err
		}
		if _, err := a.stories.React(a.ctx, auth.RoleParent, parent, 0, student, storyID, []string{"love", "clap", "like"}[i%3]); err != nil {
			return err
		}
		if i == 0 {
			if _, err := a.stories.React(a.ctx, auth.RoleStudent, studentAcc, demoCenterID, student, storyID, "smile"); err != nil {
				return err
			}
		}
	}
	return nil
}

// autoCoinRules — групповое правило «средний балл тестов» и его начисления за месяцы с проверенными тестами.
func (a *activity) autoCoinRules() error {
	if err := a.exec(`INSERT INTO coin_rules (center_id, name, scope, threshold, coin, active)
		VALUES (?, 'Средний балл тестов от 70%', 'group', 70, 20, true)`, demoCenterID); err != nil {
		return err
	}
	for _, m := range []time.Time{a.now.AddDate(0, -1, 0), a.now} {
		if _, err := a.cashier.RunAutoCoinRules(a.ctx, a.owner, demoCenterID, m); err != nil {
			return err
		}
	}
	return nil
}

// coursePermissions — демо-преподаватель передаёт свой курс в каталог центра (BR-043), центр открывает его
// другим преподавателям.
func (a *activity) coursePermissions() error {
	teacher := audit.Actor{Name: "Бахтиёр Исмоилов", Role: auth.RoleTeacher}
	own, err := a.marketplace.CreateTeacherCourse(a.ctx, teacher, demoCenterID, a.teacherID, "Олимпиадная математика",
		"Математика", "Нестандартные задачи, логика и подготовка к городской олимпиаде для 6–8 классов.")
	if err != nil {
		return err
	}
	shared, err := a.marketplace.TransferTeacherCourse(a.ctx, teacher, demoCenterID, a.teacherID, own.ID)
	if err != nil {
		return err
	}
	var others []int64
	if err := a.scan(&others, `SELECT id FROM staff WHERE center_id = ? AND role = 'teacher' AND status = 'active' AND id <> ?
		ORDER BY id LIMIT 2`, demoCenterID, a.teacherID); err != nil {
		return err
	}
	// Автор курса тоже получает доступ к копии в каталоге центра.
	for _, t := range append([]int64{a.teacherID}, others...) {
		if err := a.marketplace.GrantCoursePermission(a.ctx, a.owner, demoCenterID, shared.ID, t); err != nil {
			return err
		}
	}
	return nil
}

// lessonBalances — остаток оплаченных занятий учеников группы с поурочной оплатой (второй филиал).
func (a *activity) lessonBalances() error {
	groupA, err := a.groupID(demoGroupA)
	if err != nil {
		return err
	}
	return a.exec(`INSERT INTO lesson_balances (student_id, group_id, paid)
		SELECT id, group_id, 4 + (id % 5) FROM students WHERE group_id = ? AND status = 'active'
		ON CONFLICT (student_id, group_id) DO NOTHING`, groupA)
}

// centerIntegrations — каналы уведомлений и онлайн-оплата центров 1 и 2.
func (a *activity) centerIntegrations() error {
	for _, it := range []struct {
		center int64
		kind   string
		on     bool
	}{
		{demoCenterID, "sms", true}, {demoCenterID, "telegram", true}, {demoCenterID, "push", false}, {demoCenterID, "acquiring", true},
		{2, "sms", true}, {2, "telegram", false},
	} {
		if _, err := a.integrations.Set(a.ctx, a.platform, it.center, it.kind, it.on); err != nil {
			return err
		}
	}
	return nil
}

// platformSettings — возраст самостоятельного входа ребёнка.
func (a *activity) platformSettings() error {
	_, err := a.settings.Set(a.ctx, a.platform, "child_self_login_age", "12")
	return err
}

// topUps — заявки центров на пополнение баланса платформы: одна обработана, вторая ждёт.
func (a *activity) topUps() error {
	done, err := a.billing.RequestTopUp(a.ctx, a.owner, demoCenterID, billing.TopUpRequestInput{Amount: som(500), Note: "Пополнение для покупки SMS-пакета"})
	if err != nil {
		return err
	}
	if _, err := a.billing.ResolveTopUpRequest(a.ctx, a.platform, done.ID); err != nil {
		return err
	}
	_, err = a.billing.RequestTopUp(a.ctx, audit.Actor{Name: "Рустам Хакимов", Role: auth.RoleCenterAdmin}, 3,
		billing.TopUpRequestInput{Amount: som(900), Note: "Оплата продления тарифа «Про»"})
	return err
}

// payIntents — онлайн-оплата долгов детей второго демо-родителя (CTR-FIN-060): первое намерение по долгу
// истекло, когда родитель начал оплату заново; второе оплачено вебхуком провайдера; по второму ребёнку
// оплата начата и ждёт.
func (a *activity) payIntents() error {
	parent, err := a.accountID(demoParent2Phone)
	if err != nil {
		return err
	}
	var debts []struct{ ID, StudentID int64 }
	if err := a.scan(&debts, `SELECT c.id, c.student_id FROM charges c JOIN student_guardians g ON g.student_id = c.student_id
		WHERE c.center_id = ? AND g.account_id = ? AND c.paid_somoni < c.total_somoni ORDER BY c.student_id, c.period DESC`,
		demoCenterID, parent); err != nil {
		return err
	}
	if len(debts) < 2 || debts[0].StudentID == debts[len(debts)-1].StudentID {
		slog.Info("acquiring intents skipped (no debts of two children)")
		return nil
	}
	first, second := debts[0], debts[len(debts)-1]
	actor := audit.Actor{Role: auth.RoleParent, UID: parent}
	part := som(200)
	if _, err := a.acquiring.CreatePayIntentAmount(a.ctx, actor, parent, first.StudentID, first.ID, &part, "seed-intent-1"); err != nil {
		return err
	}
	paid, err := a.acquiring.CreatePayIntentAmount(a.ctx, actor, parent, first.StudentID, first.ID, &part, "seed-intent-2")
	if err != nil {
		return err
	}
	if _, err := a.acquiring.CreatePayIntent(a.ctx, actor, parent, second.StudentID, second.ID, "seed-intent-3"); err != nil {
		return err
	}
	body, err := json.Marshal(map[string]string{"eventId": "seed-evt-" + paid.OrderRef, "orderRef": paid.OrderRef,
		"amount": paid.Amount.String(), "status": "paid", "cardLast4": "4242"})
	if err != nil {
		return err
	}
	m := hmac.New(sha256.New, []byte(demoAcquiringSecret))
	m.Write(body)
	_, err = a.acquiring.HandleWebhook(a.ctx, demoAcquiringToken, body, hex.EncodeToString(m.Sum(nil)))
	return err
}
