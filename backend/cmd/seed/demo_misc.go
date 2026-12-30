package main

import (
	"fmt"
	"time"

	"github.com/line/eduhub-backend/internal/modules/branches"
	"github.com/line/eduhub-backend/pkg/money"
)

type demoScheme struct {
	typ         string
	rate        int64
	percent     int
	lessonPrice int64
}

// buildSalary: схемы, начисления по проведённым занятиям, аванс/штраф/премия и выплаты за прошлые месяцы.
func (e *demoEnv) buildSalary() {
	var ga, gb *demoGroup
	for _, g := range e.groups {
		switch g.Name {
		case demoGroupA:
			ga = g
		case demoGroupB:
			gb = g
		}
	}
	if ga == nil || gb == nil {
		return
	}
	teacher2 := int64(0)
	for _, g := range e.groups {
		if g.TeacherID != e.teacherID {
			teacher2 = g.TeacherID
			break
		}
	}
	teacher3 := e.id(`SELECT id FROM staff WHERE center_id = ? AND role = 'teacher' AND status = 'active' AND id NOT IN (?, ?) ORDER BY id LIMIT 1`,
		demoCenterID, e.teacherID, teacher2)

	defaults := map[int64]demoScheme{e.teacherID: {typ: "fixed", rate: 12000}}
	specific := map[[2]int64]demoScheme{
		{e.teacherID, ga.ID}: {typ: "perhead", rate: 1500},
		{e.teacherID, gb.ID}: {typ: "revshare", percent: 30, lessonPrice: gb.Price / 12},
	}
	if teacher2 != 0 {
		defaults[teacher2] = demoScheme{typ: "perhead", rate: 1800}
	}
	if teacher3 != 0 {
		defaults[teacher3] = demoScheme{typ: "fixed", rate: 10000}
	}
	for tid, s := range defaults {
		e.exec(`INSERT INTO salary_schemes (center_id, teacher_id, group_id, type, rate_somoni, percent, lesson_price_somoni)
			VALUES (?, ?, NULL, ?, ?, ?, ?) ON CONFLICT DO NOTHING`, demoCenterID, tid, s.typ, money.FromDirams(s.rate), s.percent, money.FromDirams(s.lessonPrice))
	}
	for k, s := range specific {
		e.exec(`INSERT INTO salary_schemes (center_id, teacher_id, group_id, type, rate_somoni, percent, lesson_price_somoni)
			VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING`, demoCenterID, k[0], k[1], s.typ, money.FromDirams(s.rate), s.percent, money.FromDirams(s.lessonPrice))
	}

	accrued := map[[2]int64]int64{}
	for _, l := range e.lessons {
		if !l.done || l.g.TeacherID == 0 {
			continue
		}
		sc, ok := specific[[2]int64{l.g.TeacherID, l.g.ID}]
		if !ok {
			sc, ok = defaults[l.g.TeacherID]
		}
		if !ok {
			continue
		}
		present := 0
		for _, a := range l.att {
			if a.status == "present" || a.status == "late" {
				present++
			}
		}
		var amount int64
		var detail string
		switch sc.typ {
		case "fixed":
			amount, detail = sc.rate, "Фиксированная ставка за занятие"
		case "perhead":
			amount, detail = sc.rate*int64(present), fmt.Sprintf("%d присутствовало × %d сомони", present, sc.rate/100)
		default:
			amount, detail = money.FromDirams(sc.lessonPrice).Percent(int64(sc.percent)).MulRatio(int64(present), 1).Dirams(), fmt.Sprintf("%d%% от оплаты занятия, присутствовало %d", sc.percent, present)
		}
		at := atTime(l.date, l.g.Start).Add(time.Duration(l.g.Dur+5) * time.Minute)
		e.exec(`INSERT INTO salary_accruals (center_id, teacher_id, lesson_id, amount_somoni, scheme_type, detail, at)
			VALUES (?, ?, ?, ?, ?, ?, ?) ON CONFLICT (lesson_id) DO NOTHING`, demoCenterID, l.g.TeacherID, l.id, money.FromDirams(amount), sc.typ, detail, at)
		accrued[[2]int64{l.g.TeacherID, monthStart(l.date, 0).Unix()}] += amount
	}

	type entry struct {
		teacher int64
		kind    string
		amount  int64
		reason  string
		mo      int
	}
	entries := []entry{
		{e.teacherID, "advance", 20000, "Аванс за первую половину месяца", -1},
		{e.teacherID, "bonus", 15000, "Премия за результаты пробного тестирования НЦТ", -1},
		{e.teacherID, "fine", 5000, "Опоздание на занятие без предупреждения", -2},
		{e.teacherID, "advance", 10000, "Аванс по заявлению преподавателя", 0},
	}
	if teacher2 != 0 {
		entries = append(entries, entry{teacher2, "bonus", 8000, "Премия за 100% посещаемость группы", -1})
	}
	net := map[[2]int64]int64{}
	for _, en := range entries {
		period := monthStart(e.today, en.mo)
		e.exec(`INSERT INTO salary_entries (center_id, teacher_id, kind, amount_somoni, reason, period, created_by) VALUES (?, ?, ?, ?, ?, ?, ?)`,
			demoCenterID, en.teacher, en.kind, money.FromDirams(en.amount), en.reason, period, demoAdminName)
		sign := int64(1)
		if en.kind != "bonus" {
			sign = -1
		}
		net[[2]int64{en.teacher, period.Unix()}] += sign * en.amount
	}
	for _, tid := range []int64{e.teacherID, teacher2} {
		if tid == 0 {
			continue
		}
		for _, mo := range []int{-2, -1} {
			period := monthStart(e.today, mo)
			key := [2]int64{tid, period.Unix()}
			amount := accrued[key] + net[key]
			if amount <= 0 {
				continue
			}
			e.exec(`INSERT INTO salary_payouts (center_id, teacher_id, period, amount_somoni, paid_by, paid_at) VALUES (?, ?, ?, ?, ?, ?)
				ON CONFLICT DO NOTHING`, demoCenterID, tid, period, money.FromDirams(amount), demoAdminName, atTime(period.AddDate(0, 1, 4), "11:00"))
		}
	}
}

// buildNPS: ежемесячные оценки (часть тревожных, 1–3) и оценки после пробного урока.
func (e *demoEnv) buildNPS() {
	stars := []int{5, 4, 5, 3, 4, 5, 2, 4, 1, 5, 4, 3}
	comments := map[int]string{
		5: "Очень нравится преподаватель, ребёнок ходит с удовольствием",
		4: "Хорошие занятия, хотелось бы больше практики",
		3: "Нормально, но группа большая",
		2: "Часто переносят занятия",
		1: "Не устроило качество объяснения, просим связаться",
	}
	n := 0
	for _, g := range e.groups {
		if g.Name != demoGroupA && g.Name != demoGroupB {
			continue
		}
		for i, s := range g.Students {
			if i%2 != 0 {
				continue
			}
			for _, mo := range []int{-1, 0} {
				st := stars[(n+mo+1)%len(stars)]
				var rater any
				if s.AccountID != 0 {
					rater = s.AccountID
				}
				e.exec(`INSERT INTO nps_responses (tenant_id, student_id, rater_account_id, kind, period, stars, comment, alert, created_at)
					VALUES (?, ?, ?, 'monthly', ?, ?, ?, ?, ?) ON CONFLICT DO NOTHING`,
					demoCenterID, s.ID, rater, monthStart(e.today, mo), st, comments[st], st <= 3,
					e.now.AddDate(0, 0, mo*20-(i%5)))
				n++
			}
		}
	}
	for i, sid := range e.studentIDs[len(e.studentIDs)-6:] {
		st := stars[(i*2+1)%len(stars)]
		e.exec(`INSERT INTO nps_responses (tenant_id, student_id, kind, stars, comment, alert, created_at) VALUES (?, ?, 'trial', ?, ?, ?, ?)`,
			demoCenterID, sid, st, comments[st], st <= 3, e.now.AddDate(0, 0, -(3+i*4)))
	}
}

func (e *demoEnv) buildNotifications() {
	type nt struct {
		phone, channel, tpl, body, status string
		ageH                              int
	}
	items := []nt{
		{demoStudentPhone, "push", "payment.accepted", "Платёж принят. Спасибо за оплату обучения.", "sent", 30},
		{demoStudentPhone, "push", "charge.overdue", "Напоминание: есть неоплаченное начисление за текущий месяц.", "sent", 6},
		{demoParentPhone, "sms", "payment.accepted", "Оплата за обучение получена. Квитанция доступна в приложении.", "sent", 52},
		{demoParentPhone, "telegram", "charge.overdue", "Напоминание: до конца месяца осталось оплатить обучение.", "sent", 8},
		{demoTeacherPhone, "push", "security.alert", "Выполнен вход в кабинет преподавателя с нового устройства.", "sent", 20},
		{demoTeacherPhone, "sms", "security.alert", "Код подтверждения отправлен повторно.", "failed", 4},
		{demoStudent2Phone, "push", "payment.accepted", "Платёж принят. Спасибо за оплату обучения.", "sent", 70},
		{demoParent2Phone, "sms", "charge.overdue", "Напоминание об оплате обучения для двух детей.", "pending", 1},
	}
	for i, it := range items {
		acc := e.id("SELECT id FROM accounts WHERE phone = ?", it.phone)
		if acc == 0 {
			continue
		}
		at := e.now.Add(-time.Duration(it.ageH) * time.Hour)
		var sent any
		attempts := 0
		switch it.status {
		case "sent":
			sent, attempts = at.Add(time.Minute), 1
		case "failed":
			attempts = 3
		}
		e.exec(`INSERT INTO notifications (account_id, center_id, event_key, channel, template_key, lang, body, status, attempts, created_at, sent_at)
			VALUES (?, ?, ?, ?, ?, 'ru', ?, ?, ?, ?, ?) ON CONFLICT (event_key) DO NOTHING`,
			acc, demoCenterID, fmt.Sprintf("seed-demo-%d-%d", acc, i), it.channel, it.tpl, it.body, it.status, attempts, at, sent)
	}
}

// buildLeads: заявки каталога по всем статусам воронки.
func (e *demoEnv) buildLeads() {
	var ga, gb int64
	for _, g := range e.groups {
		switch g.Name {
		case demoGroupA:
			ga = g.ID
		case demoGroupB:
			gb = g.ID
		}
	}
	// Воронка BR-056: источники «Каталог», «Приложение», «Звонок», «Визит», «Соцсети»; trialD — дата пробного
	// относительно сегодня (0 — нет).
	leads := []struct {
		name, parent, phone, source, note, status, reason string
		group                                             int64
		ageD, trialD                                      int
	}{
		{"Фарзона Рахимова", "Нигора Рахимова", "+992931230101", "catalog", "Хочет попробовать занятие в субботу", "new", "", ga, 1, 0},
		{"Комрон Азизов", "Дилшод Азизов", "+992931230102", "app", "", "new", "", 0, 2, 0},
		{"Мехрона Саидова", "Лайло Саидова", "+992931230103", "catalog", "Интересует подготовка к НЦТ", "contacted", "", gb, 5, 0},
		{"Аъзам Юсупов", "Бахтиёр Юсупов", "+992931230104", "social", "Просили перезвонить вечером", "contacted", "", 0, 8, 0},
		{"Зарина Каримова", "Фарида Каримова", "+992931230105", "call", "Пробное занятие назначено", "trial_booked", "", ga, 3, 2},
		{"Нодир Шарипов", "Умед Шарипов", "+992931230106", "visit", "Пришёл по рекомендации, понравилось", "came", "", gb, 14, -2},
		{"Шахзод Раҷабов", "Фируза Раҷабова", "+992931230110", "catalog", "Не пришёл, просили перенести", "no_show", "", ga, 9, -3},
		{"Дилноза Назарова", "Ситора Назарова", "+992931230107", "catalog", "Записана в группу", "enrolled", "", ga, 21, -18},
		{"Рахим Одинаев", "Фарход Одинаев", "+992931230108", "app", "Записан в группу", "enrolled", "", gb, 28, -25},
		{"Сабрина Мирзоева", "Гулнора Мирзоева", "+992931230109", "catalog", "", "lost", "Выбрали другой центр, далеко ехать", 0, 18, 0},
	}
	for _, l := range leads {
		var gid, trial any
		if l.group != 0 {
			gid = l.group
		}
		if l.trialD != 0 {
			trial = e.now.AddDate(0, 0, l.trialD).Format("2006-01-02")
		}
		ts := e.now.AddDate(0, 0, -l.ageD)
		e.exec(`INSERT INTO catalog_leads (tenant_id, group_id, name, phone, source, note, status, created_at, updated_at, parent_name, trial_date, lost_reason)
			VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`, demoCenterID, gid, l.name, l.phone, l.source, l.note, l.status, ts, ts.Add(6*time.Hour), l.parent, trial, l.reason)
	}
}

// buildPlatformItems: заявки на подключение центров и заявки филиалов на модерацию.
func (e *demoEnv) buildPlatformItems() {
	e.exec(`INSERT INTO connect_requests (center_name, city, direction, owner_name, phone, email, comment, status, created_at)
		VALUES ('Школа «Нур»', 'Душанбе', 'Языки', 'Шукрона Хусейнова', '+992901112233', 'nur@example.tj', 'Хотим подключить два филиала', 'pending', ?)`, e.now.AddDate(0, 0, -1))
	e.exec(`INSERT INTO connect_requests (center_name, city, direction, owner_name, phone, email, comment, status, created_at, center_id, processed_at)
		VALUES ('Академия «Парвоз»', 'Худжанд', 'Программирование', 'Ёдгор Насриддинов', '+992927778899', 'parvoz@example.tj', '', 'processed', ?, ?, ?)`,
		e.now.AddDate(0, 0, -12), demoCenterID, e.now.AddDate(0, 0, -10))
	e.exec(`INSERT INTO connect_requests (center_name, city, direction, owner_name, phone, email, comment, status, created_at, decline_reason, processed_at)
		VALUES ('Студия «Мастер»', 'Куляб', 'Творчество', 'Рухшона Давлатова', '+992985550011', '', 'Нужна тестовая неделя', 'declined', ?, 'Нет подтверждённого адреса помещения', ?)`,
		e.now.AddDate(0, 0, -20), e.now.AddDate(0, 0, -18))

	// Заявка привязывается к филиалу при подаче, независимо от статуса модерации (как в moderation.Service):
	// у заявки нет своего названия, оно берётся из филиала.
	type sub struct {
		name, addr, status, reason string
		lat, lng                   float64
		ageD                       int
		gpsOK                      bool
	}
	for _, s := range []sub{
		{"Филиал «Сино»", "ул. Рудаки, 114", "published", "", 38.5598, 68.7740, 40, true},
		{"Филиал «Исмоили Сомони»", "пр. Исмоила Сомони, 27", "pending", "", 38.5737, 68.7864, 2, true},
		{"Филиал «Фирдавси»", "ул. Айни, 52", "returned", "Уточните адрес и приложите фото входа", 38.5412, 68.7501, 9, false},
	} {
		ts := e.now.AddDate(0, 0, -s.ageD)
		var decided any
		if s.status != "pending" {
			decided = ts.Add(24 * time.Hour)
		}
		e.exec(`INSERT INTO branch_submissions (center_id, city, district, address, phone, gps_lat, gps_lng, geo_lat, geo_lng,
				desc_ru, status, reason, gps_ok, submitted_at, submitted_by, decided_at, branch_id)
			VALUES (?, 'Душанбе', 'Центр', ?, '+992 90 100 10 01', ?, ?, ?, ?, 'Филиал учебного центра', ?, ?, ?, ?, ?, ?, ?)`,
			demoCenterID, s.addr, s.lat, s.lng, s.lat, s.lng, s.status, s.reason, s.gpsOK, ts, demoAdminName, decided, e.branchID(s.name))
	}
}

// branchID — филиал демо-центра по названию (находит или создаёт, как при подаче заявки на модерацию).
func (e *demoEnv) branchID(name string) *int64 {
	if e.err != nil {
		return nil
	}
	id, err := branches.EnsureID(e.ctx, e.tx, demoCenterID, name)
	if err != nil {
		e.err = fmt.Errorf("branch %q: %w", name, err)
	}
	return id
}

// buildAssets: инвентарь центра с выдачей ученику и сотруднику.
func (e *demoEnv) buildAssets() {
	type asset struct {
		name, category, status string
	}
	items := []asset{
		{"Ноутбук Lenovo IdeaPad №1", "Техника", "issued"},
		{"Ноутбук Lenovo IdeaPad №2", "Техника", "available"},
		{"Проектор Epson EB-X06", "Техника", "available"},
		{"Набор робототехники LEGO Education", "Оборудование", "issued"},
		{"Графический планшет Wacom", "Техника", "available"},
		{"Комплект учебников по математике", "Книги", "available"},
	}
	ids := make([]int64, len(items))
	for i, it := range items {
		ids[i] = e.id(`INSERT INTO assets (center_id, name, category, status) VALUES (?, ?, ?, ?) RETURNING id`, demoCenterID, it.name, it.category, it.status)
	}
	if len(e.studentIDs) == 0 {
		return
	}
	e.exec(`INSERT INTO asset_issues (center_id, asset_id, holder_kind, holder_id, note, status, issued_at) VALUES (?, ?, 'staff', ?, 'Для занятий по математике', 'issued', ?)`,
		demoCenterID, ids[0], e.teacherID, e.now.AddDate(0, 0, -14))
	e.exec(`INSERT INTO asset_issues (center_id, asset_id, holder_kind, holder_id, note, status, issued_at) VALUES (?, ?, 'student', ?, 'На время проекта по робототехнике', 'issued', ?)`,
		demoCenterID, ids[3], e.studentIDs[0], e.now.AddDate(0, 0, -5))
	e.exec(`INSERT INTO asset_issues (center_id, asset_id, holder_kind, holder_id, note, status, issued_at, returned_at) VALUES (?, ?, 'student', ?, 'Домашняя работа', 'returned', ?, ?)`,
		demoCenterID, ids[5], e.studentIDs[1], e.now.AddDate(0, 0, -30), e.now.AddDate(0, 0, -23))
}
