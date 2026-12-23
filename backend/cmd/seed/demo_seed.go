package main

import (
	"context"
	"fmt"
	"github.com/line/eduhub-backend/pkg/money"
	"log/slog"
	"strconv"
	"strings"
	"time"

	"github.com/line/eduhub-backend/internal/config"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

const (
	demoPassword            = "Demo12345"
	demoCenterID      int64 = 1
	demoStudentPhone        = "+992900000001"
	demoParentPhone         = "+992900000002"
	demoTeacherPhone        = "+992900000003"
	demoStudent2Phone       = "+992900000004"
	demoStudent3Phone       = "+992900000005"
	demoParent2Phone        = "+992900000006"
	demoAdminName           = "Анна Смирнова"
)

// Демо-группы центра 1 для демо-преподавателя; по именам определяется, что наполнение уже создано.
const (
	demoGroupA = "Математика 7 класс · вечерняя"
	demoGroupB = "Подготовка к НЦТ · интенсив"
)

var tjt = time.FixedZone("TJT", 5*3600)

// demoEnv — общий контекст демо-наполнения: одна транзакция, «липкая» ошибка (первая ошибка блокирует остальное).
type demoEnv struct {
	ctx   context.Context
	tx    *gorm.DB
	now   time.Time
	today time.Time // календарная дата по Душанбе (00:00 UTC в качестве значения DATE)
	err   error

	teacherID  int64
	accounts   map[string]int64
	groups     []*demoGroup
	lessons    []*demoLesson
	txSeq      int
	shifts     map[string]int64
	cashier    string
	studentIDs []int64
}

type demoStudent struct {
	ID        int64
	Joined    time.Time
	Blocked   bool
	AccountID int64
	Coin      int
}

type demoGroup struct {
	ID        int64
	TeacherID int64
	Name      string
	Course    string
	Days      []int
	Start     string
	Dur       int
	Price     int64
	Visit     int
	Students  []demoStudent
}

type demoAtt struct {
	student int64
	status  string
	grade   *int
}

type demoLesson struct {
	id    int64
	g     *demoGroup
	date  time.Time
	done  bool
	att   []demoAtt
	index int
}

func (e *demoEnv) exec(q string, a ...any) {
	if e.err != nil {
		return
	}
	if err := e.tx.WithContext(e.ctx).Exec(q, a...).Error; err != nil {
		e.err = fmt.Errorf("%s: %w", firstLine(q), err)
	}
}

func (e *demoEnv) id(q string, a ...any) int64 {
	if e.err != nil {
		return 0
	}
	var v int64
	if err := e.tx.WithContext(e.ctx).Raw(q, a...).Scan(&v).Error; err != nil {
		e.err = fmt.Errorf("%s: %w", firstLine(q), err)
	}
	return v
}

func (e *demoEnv) scan(dst any, q string, a ...any) {
	if e.err != nil {
		return
	}
	if err := e.tx.WithContext(e.ctx).Raw(q, a...).Scan(dst).Error; err != nil {
		e.err = fmt.Errorf("%s: %w", firstLine(q), err)
	}
}

func firstLine(q string) string {
	q = strings.TrimSpace(q)
	if i := strings.IndexByte(q, '\n'); i > 0 {
		q = q[:i]
	}
	if len(q) > 60 {
		q = q[:60]
	}
	return q
}

func atTime(date time.Time, hhmm string) time.Time {
	h, m := 9, 0
	if p := strings.SplitN(hhmm, ":", 2); len(p) == 2 {
		h, _ = strconv.Atoi(p[0])
		m, _ = strconv.Atoi(p[1])
	}
	return time.Date(date.Year(), date.Month(), date.Day(), h, m, 0, 0, tjt).UTC()
}

func mondayIdx(d time.Time) int { return (int(d.Weekday()) + 6) % 7 }

func monthStart(base time.Time, offset int) time.Time {
	return time.Date(base.Year(), base.Month()+time.Month(offset), 1, 0, 0, 0, 0, time.UTC)
}

// seedDemo наполняет центр 1 реалистичными данными и демо-учётками. В production не делает ничего.
// Идемпотентен: учётки — ON CONFLICT DO NOTHING, остальное создаётся один раз (по наличию демо-групп).
func seedDemo(ctx context.Context, db *gorm.DB, cfg config.Config) error {
	if cfg.IsProd() {
		slog.Info("demo data skipped (production)")
		return nil
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(demoPassword), cfg.BcryptCost)
	if err != nil {
		return fmt.Errorf("demo: bcrypt: %w", err)
	}
	now := time.Now().UTC()
	loc := now.In(tjt)
	err = db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		e := &demoEnv{
			ctx: ctx, tx: tx, now: now, accounts: map[string]int64{}, shifts: map[string]int64{},
			today:   time.Date(loc.Year(), loc.Month(), loc.Day(), 0, 0, 0, 0, time.UTC),
			cashier: "Мадина Саидова",
		}
		e.access(string(hash))
		if e.err != nil || e.teacherID == 0 {
			return e.err
		}
		if e.id("SELECT count(*) FROM groups WHERE center_id = ? AND name IN (?, ?)", demoCenterID, demoGroupA, demoGroupB) > 0 {
			return e.err
		}
		e.buildGroups()
		e.buildLessons()
		e.buildPoints()
		e.buildTests()
		e.buildDiscounts()
		e.buildCharges()
		e.buildExpenses()
		e.buildSalary()
		e.buildNPS()
		e.buildNotifications()
		e.buildLeads()
		e.buildPlatformItems()
		e.buildAssets()
		return e.err
	})
	if err != nil {
		return fmt.Errorf("seed demo: %w", err)
	}
	slog.Info("demo data seeded", "centerId", demoCenterID)
	return nil
}

func (e *demoEnv) account(phone, name string) int64 {
	id := e.id(`INSERT INTO accounts (phone, display_name, locale, status) VALUES (?, ?, 'ru', 'active')
		ON CONFLICT (phone) DO UPDATE SET updated_at = now() RETURNING id`, phone, name)
	e.accounts[phone] = id
	return id
}

func (e *demoEnv) membership(accountID int64, role string) {
	e.exec(`INSERT INTO memberships (account_id, tenant_id, role, status, created_by) VALUES (?, ?, ?, 'active', 'seed')
		ON CONFLICT (account_id, tenant_id, role) DO NOTHING`, accountID, demoCenterID, role)
}

func (e *demoEnv) guardian(studentID, accountID int64, relation string) {
	e.exec(`INSERT INTO student_guardians (tenant_id, student_id, account_id, relation, status, created_by)
		VALUES (?, ?, ?, ?, 'active', 'seed') ON CONFLICT (student_id, account_id) DO NOTHING`,
		demoCenterID, studentID, accountID, relation)
}

// access создаёт веб-учётки, преподавателя и аккаунты по телефону; запоминает демо-преподавателя.
func (e *demoEnv) access(hash string) {
	e.exec(`INSERT INTO users (login, password_hash, role, name, tenant_id, must_change_password, active, password_changed_at)
		VALUES ('demo_admin', ?, 'superadmin', 'Демо Суперадмин', NULL, false, true, now()) ON CONFLICT (login) DO NOTHING`, hash)
	e.exec(`INSERT INTO users (login, password_hash, role, name, tenant_id, must_change_password, active, password_changed_at)
		VALUES ('demo_center', ?, 'center_admin', 'Демо Администратор', ?, false, true, now()) ON CONFLICT (login) DO NOTHING`, hash, demoCenterID)

	e.teacherID = e.id(`SELECT g.teacher_id FROM students s JOIN groups g ON g.id = s.group_id
		WHERE s.center_id = ? AND s.phone = ? AND g.teacher_id IS NOT NULL LIMIT 1`, demoCenterID, demoStudentPhone)
	if e.teacherID == 0 {
		e.teacherID = e.id("SELECT id FROM staff WHERE center_id = ? AND role = 'teacher' AND status = 'active' ORDER BY id LIMIT 1", demoCenterID)
	}
	if e.err != nil || e.teacherID == 0 {
		slog.Info("demo teacher skipped (no teacher in center 1)")
		return
	}
	acc := e.account(demoTeacherPhone, "Демо Преподаватель")
	e.exec("UPDATE staff SET account_id = ?, updated_at = now() WHERE id = ?", acc, e.teacherID)
	e.membership(acc, "teacher")
	e.exec(`INSERT INTO access_credentials (owner_kind, owner_id, login, password_hash, must_change)
		VALUES ('staff', ?, 'demo_teacher', ?, false) ON CONFLICT DO NOTHING`, e.teacherID, hash)
}

// buildGroups: существующие группы демо-преподавателя и второго преподавателя + две новые группы.
func (e *demoEnv) buildGroups() {
	demoGroupID := e.id("SELECT group_id FROM students WHERE center_id = ? AND phone = ?", demoCenterID, demoStudentPhone)
	other := e.id("SELECT id FROM groups WHERE center_id = ? AND id <> ? AND status = 'active' ORDER BY id LIMIT 1", demoCenterID, demoGroupID)
	for _, gid := range []int64{demoGroupID, other} {
		if gid == 0 {
			continue
		}
		var row struct {
			ID, TeacherID      int64
			PriceDiram         money.Somoni
			Name, Course, Days string
			StartTime          string
			DurationMin        int
			VisitPoints        int
		}
		e.scan(&row, `SELECT id, COALESCE(teacher_id, 0) AS teacher_id, price_somoni, name, course, days, start_time,
			duration_min, visit_points FROM groups WHERE id = ?`, gid)
		g := &demoGroup{ID: row.ID, TeacherID: row.TeacherID, Name: row.Name, Course: row.Course, Days: parseDays(row.Days),
			Start: row.StartTime, Dur: row.DurationMin, Visit: row.VisitPoints}
		g.Price = int64(35000)
		if gid == other {
			g.Price = 40000
		}
		if row.PriceDiram > 0 {
			g.Price = row.PriceDiram.Dirams()
		}
		e.exec("UPDATE groups SET price_somoni = ?, updated_at = now() WHERE id = ? AND price_somoni = 0", money.FromDirams(g.Price), g.ID)
		e.scan(&g.Students, `SELECT id, joined_at AS joined, (status = 'blocked') AS blocked, COALESCE(account_id, 0) AS account_id, coin
			FROM students WHERE group_id = ? ORDER BY id`, g.ID)
		e.groups = append(e.groups, g)
	}

	var br struct {
		ID     *int64
		Branch string
	}
	e.scan(&br, "SELECT branch_id AS id, branch FROM groups WHERE id = ?", demoGroupID)
	if br.Branch == "" {
		br.Branch = "Главный филиал"
	}
	var bid any
	if br.ID != nil {
		bid = *br.ID
	}
	start := e.today.AddDate(0, 0, -60)
	end := e.today.AddDate(0, 0, 90)
	mk := func(name, course, days, startTime string, dur int, price int64, hw int) *demoGroup {
		id := e.id(`INSERT INTO groups (center_id, name, course, branch, branch_id, teacher_id, status, days, start_time,
			duration_min, hw_points, visit_points, exam_day, exam_points, capacity, starts_at, ends_at, price_somoni)
			VALUES (?, ?, ?, ?, ?, ?, 'active', ?, ?, ?, ?, 1, 5, 50, 16, ?, ?, ?) RETURNING id`,
			demoCenterID, name, course, br.Branch, bid, e.teacherID, days, startTime, dur, hw, start, end, money.FromDirams(price))
		return &demoGroup{ID: id, TeacherID: e.teacherID, Name: name, Course: course, Days: parseDays(days), Start: startTime, Dur: dur, Price: price, Visit: 1}
	}
	ga := mk(demoGroupA, "Математика", "0,2,4", "17:00", 90, 45000, 5)
	gb := mk(demoGroupB, "Подготовка к НЦТ", "1,3,5", "15:30", 120, 60000, 8)
	e.groups = append(e.groups, ga, gb)

	phones := [][]string{
		{demoStudent2Phone, "Шахзода Исмоилова"},
		{demoStudent3Phone, "Саидали Назаров"},
	}
	for gi, g := range []*demoGroup{ga, gb} {
		for i := 0; i < 9; i++ {
			name := demoPersonName(gi*9 + i + 3)
			phone := fmt.Sprintf("+992 91 %03d %02d %02d", 520+gi*20+i, 10+i, 20+i)
			accPhone := ""
			if i == 0 {
				name, accPhone = phones[gi][1], phones[gi][0]
			}
			joined := e.today.AddDate(0, 0, -(46 + i%5))
			sid := e.id(`INSERT INTO students (center_id, name, phone, status, group_id, joined_at, coin, birth_date)
				VALUES (?, ?, ?, 'active', ?, ?, 0, ?) RETURNING id`,
				demoCenterID, name, phone, g.ID, joined, time.Date(2009+i%6, time.Month(1+i%12), 1+(i*3)%27, 0, 0, 0, 0, time.UTC))
			st := demoStudent{ID: sid, Joined: joined}
			if accPhone != "" {
				acc := e.account(accPhone, name)
				e.exec("UPDATE students SET account_id = ?, phone = ?, updated_at = now() WHERE id = ?", acc, accPhone, sid)
				e.membership(acc, "student")
				st.AccountID = acc
			}
			g.Students = append(g.Students, st)
		}
	}
	// Родители: второй родитель ведёт двух детей, демо-родитель получает ещё одного ребёнка.
	par2 := e.account(demoParent2Phone, "Мунира Исмоилова")
	e.membership(par2, "parent")
	parent1 := e.account(demoParentPhone, "Демо Родитель")
	e.membership(parent1, "parent")
	e.guardian(ga.Students[0].ID, par2, "Мать")
	e.guardian(gb.Students[0].ID, par2, "Мать")
	e.guardian(ga.Students[0].ID, parent1, "Родитель")

	for _, g := range e.groups {
		for _, s := range g.Students {
			e.studentIDs = append(e.studentIDs, s.ID)
		}
	}
}

func parseDays(s string) []int {
	var out []int
	for _, p := range strings.Split(s, ",") {
		if n, err := strconv.Atoi(strings.TrimSpace(p)); err == nil {
			out = append(out, n)
		}
	}
	return out
}

var (
	demoMale   = []string{"Саидали", "Рустам", "Фирдавс", "Умар", "Далер", "Шахбоз", "Абдулло", "Мухаммад", "Бехруз", "Фаррух", "Сухроб", "Алишер"}
	demoFemale = []string{"Шахзода", "Мадина", "Зарина", "Нилуфар", "Фарангис", "Лайло", "Мунира", "Сабрина", "Рузия", "Парвина", "Гулрух", "Дильноза"}
	demoLast   = []string{"Исмоилов", "Назаров", "Рахимов", "Каримов", "Шарипов", "Сафаров", "Хакимов", "Мирзоев", "Одинаев", "Юсупов"}
)

func demoPersonName(i int) string {
	last := demoLast[(i*7+3)%len(demoLast)]
	if i%2 == 0 {
		return demoMale[(i*5)%len(demoMale)] + " " + last
	}
	f := demoFemale[(i*5)%len(demoFemale)]
	if strings.HasSuffix(last, "й") {
		return f + " " + strings.TrimSuffix(last, "й") + "ая"
	}
	return f + " " + last + "а"
}
