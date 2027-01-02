package integration_test

import (
	"encoding/json"
	"strconv"
	"strings"
	"testing"
	"time"
)

// statsFixture — журнал группы для LRN-TCH-070 / BR-062: у первого ученика 10 отметок проведённых занятий
// (7 «Присутствовал», 1 «Опоздал», 1 «Пропустил без причины», 1 «Уважительная причина»), оценки 4 из 5 и 90 из 100;
// у второго отметок нет. Отметки непроведённого занятия и занятия другой группы не учитываются.
type statsFixture struct {
	*teacherEnv
	s1, s2, otherGroup, outsider int64
	lessons                      []int64 // проведённые занятия группы по возрастанию даты
}

func newStatsFixture(t *testing.T) *statsFixture {
	t.Helper()
	e := newTeacherEnv(t)
	f := &statsFixture{teacherEnv: e}
	var ids []int64
	e.db.Raw("SELECT id FROM students WHERE group_id = ? ORDER BY id", e.gid).Scan(&ids)
	if len(ids) != 2 {
		t.Fatalf("в группе %d учеников", len(ids))
	}
	f.s1, f.s2 = ids[0], ids[1]

	cab := newCabinet(e.db)
	grp, err := cab.GroupCreate(t.Context(), e.center, groupInput(e.other, "Пн, Ср, Пт", "09:00"))
	if err != nil {
		t.Fatal(err)
	}
	f.otherGroup = grp.ID
	f.outsider = addStudent(t, cab, e.center, 30)
	if _, err := cab.AddStudentToGroup(t.Context(), e.center, f.otherGroup, f.outsider); err != nil {
		t.Fatal(err)
	}

	statuses := []string{"present", "present", "present", "late", "present", "absent", "present", "excused", "present", "present"}
	day := time.Date(2026, 2, 2, 0, 0, 0, 0, time.UTC)
	for i, st := range statuses {
		lid := f.lesson(e.gid, day.AddDate(0, 0, i), "conducted")
		f.lessons = append(f.lessons, lid)
		grade, scale := "NULL", "NULL"
		switch i {
		case 0:
			grade, scale = "4", "5"
		case 1:
			grade, scale = "90", "100"
		}
		f.exec("INSERT INTO attendance (lesson_id, student_id, status, late_min, grade, grade_scale, tags) VALUES (?, ?, ?, ?, "+grade+", "+scale+", ?)",
			lid, f.s1, st, map[bool]int{true: 7}[st == "late"], map[bool]string{true: "Активность"}[i == 9])
	}
	// не учитываются: отметка у непроведённого занятия и у занятия другой группы
	f.exec("INSERT INTO attendance (lesson_id, student_id, status) VALUES (?, ?, 'absent')", f.lesson(e.gid, day.AddDate(0, 0, 20), "planned"), f.s1)
	f.exec("INSERT INTO attendance (lesson_id, student_id, status, grade, grade_scale) VALUES (?, ?, 'absent', 1, 5)", f.lesson(f.otherGroup, day.AddDate(0, 0, 1), "conducted"), f.s1)

	// баллы: два начисления в группе (преподаватель и администратор), одно — в другой группе
	at := day.Add(12 * time.Hour)
	f.exec("INSERT INTO point_grants (center_id, group_id, student_id, amount, reason, at) VALUES (?, ?, ?, 10, 'активность на уроке', ?)", e.center, e.gid, f.s1, at)
	f.exec("INSERT INTO point_grants (center_id, group_id, student_id, lesson_id, amount, reason, at) VALUES (?, ?, ?, ?, 5, 'помощь группе', ?)", e.center, e.gid, f.s1, f.lessons[3], at.Add(time.Hour))
	f.exec("INSERT INTO point_grants (center_id, group_id, student_id, amount, reason, at) VALUES (?, ?, ?, 100, 'другая группа', ?)", e.center, f.otherGroup, f.s1, at)

	// родители: активный опекун показывается, отозванный — нет
	mother := f.account("+992900777001", "Мадина Каримова")
	father := f.account("+992900777002", "Рустам Каримов")
	f.exec("INSERT INTO student_guardians (tenant_id, student_id, account_id, relation, status) VALUES (?, ?, ?, 'Мать', 'active')", e.center, f.s1, mother)
	f.exec("INSERT INTO student_guardians (tenant_id, student_id, account_id, relation, status) VALUES (?, ?, ?, 'Отец', 'revoked')", e.center, f.s1, father)
	return f
}

func (f *statsFixture) exec(sql string, args ...any) {
	f.t.Helper()
	if err := f.db.Exec(sql, args...).Error; err != nil {
		f.t.Fatalf("%s: %v", sql, err)
	}
}

func (f *statsFixture) lesson(gid int64, date time.Time, status string) int64 {
	f.t.Helper()
	var id int64
	err := f.db.Raw(`INSERT INTO lessons (center_id, group_id, date, start_time, duration_min, status, conducted_at)
		VALUES (?, ?, ?, '09:00', 90, ?, CASE WHEN ? = 'conducted' THEN now() END) RETURNING id`,
		f.center, gid, date.Format(time.DateOnly), status, status).Scan(&id).Error
	if err != nil || id == 0 {
		f.t.Fatalf("занятие: %v", err)
	}
	return id
}

func (f *statsFixture) account(phone, name string) int64 {
	f.t.Helper()
	var id int64
	if err := f.db.Raw("INSERT INTO accounts (phone, display_name, status) VALUES (?, ?, 'active') RETURNING id", phone, name).Scan(&id).Error; err != nil || id == 0 {
		f.t.Fatalf("аккаунт: %v", err)
	}
	return id
}

func (f *statsFixture) get(tok, path string, out any) int {
	f.t.Helper()
	code, body := f.call(tok, "GET", path, "")
	if code == 200 && out != nil {
		if err := json.Unmarshal([]byte(body), out); err != nil {
			f.t.Fatalf("%s: %v (%s)", path, err, body)
		}
	}
	return code
}

type statsStudent struct {
	ID            int64 `json:"id"`
	AttendancePct *int  `json:"attendancePct"`
	AvgGradePct   *int  `json:"avgGradePct"`
	Points        int   `json:"points"`
}

func TestBR062_GroupRosterStats(t *testing.T) {
	f := newStatsFixture(t)
	var g struct {
		AttendancePct *int           `json:"attendancePct"`
		Students      []statsStudent `json:"students"`
	}
	if code := f.get(f.token(f.center, &f.tid), gp(f.gid), &g); code != 200 {
		t.Fatalf("группа: %d", code)
	}
	if g.AttendancePct == nil || *g.AttendancePct != 89 {
		t.Fatalf("посещаемость группы: %v, ожидалось 89", g.AttendancePct)
	}
	by := map[int64]statsStudent{}
	for _, s := range g.Students {
		by[s.ID] = s
	}
	s1, s2 := by[f.s1], by[f.s2]
	if s1.AttendancePct == nil || *s1.AttendancePct != 89 || s1.AvgGradePct == nil || *s1.AvgGradePct != 85 || s1.Points != 15 {
		t.Fatalf("ученик с отметками: %+v", s1)
	}
	if s2.AttendancePct != nil || s2.AvgGradePct != nil || s2.Points != 0 {
		t.Fatalf("ученик без отметок: %+v", s2)
	}
}

func TestLRNTCH070_StudentCard(t *testing.T) {
	f := newStatsFixture(t)
	own := f.token(f.center, &f.tid)
	path := gp(f.gid) + "/students/" + strconv.FormatInt(f.s1, 10)
	var c struct {
		ID            int64 `json:"id"`
		GroupID       int64 `json:"groupId"`
		AttendancePct *int  `json:"attendancePct"`
		Absences      int   `json:"absences"`
		AvgGradePct   *int  `json:"avgGradePct"`
		Points        int   `json:"points"`
		LastLessons   []struct {
			LessonID int64  `json:"lessonId"`
			Date     string `json:"date"`
			Status   string `json:"status"`
			LateMin  int    `json:"lateMin"`
			Tags     string `json:"tags"`
		} `json:"lastLessons"`
		Parents []struct {
			AccountID int64  `json:"accountId"`
			Name      string `json:"name"`
			Relation  string `json:"relation"`
		} `json:"parents"`
	}
	code, raw := f.call(own, "GET", path, "")
	if code != 200 {
		t.Fatalf("карточка: %d %s", code, raw)
	}
	if err := json.Unmarshal([]byte(raw), &c); err != nil {
		t.Fatal(err)
	}
	if c.ID != f.s1 || c.GroupID != f.gid || c.AttendancePct == nil || *c.AttendancePct != 89 || c.Absences != 1 ||
		c.AvgGradePct == nil || *c.AvgGradePct != 85 || c.Points != 15 {
		t.Fatalf("показатели: %s", raw)
	}
	if len(c.LastLessons) != 5 || c.LastLessons[0].LessonID != f.lessons[9] || c.LastLessons[4].LessonID != f.lessons[5] ||
		c.LastLessons[0].Tags != "Активность" || c.LastLessons[4].Status != "absent" {
		t.Fatalf("последние занятия: %s", raw)
	}
	if len(c.Parents) != 1 || c.Parents[0].Name != "Мадина Каримова" || c.Parents[0].Relation != "Мать" {
		t.Fatalf("родители: %s", raw)
	}
	for _, leak := range []string{"phone", "+99290", "debt", "balance", "photo"} {
		if strings.Contains(strings.ToLower(raw), leak) {
			t.Fatalf("в карточке лишнее %q: %s", leak, raw)
		}
	}

	if code := f.get(f.token(f.center, &f.other), path, nil); code != 404 {
		t.Fatalf("чужая группа: %d", code)
	}
	if code := f.get(own, gp(f.gid)+"/students/"+strconv.FormatInt(f.outsider, 10), nil); code != 404 {
		t.Fatalf("ученик не из группы: %d", code)
	}
}

func TestLRNTCH070_PointGrantsHistory(t *testing.T) {
	f := newStatsFixture(t)
	own := f.token(f.center, &f.tid)
	var h struct {
		Items []struct {
			StudentID   int64  `json:"studentId"`
			StudentName string `json:"studentName"`
			Amount      int    `json:"amount"`
			Reason      string `json:"reason"`
			LessonID    *int64 `json:"lessonId"`
		} `json:"items"`
		Total    int `json:"total"`
		Page     int `json:"page"`
		PageSize int `json:"pageSize"`
	}
	if code := f.get(own, gp(f.gid)+"/point-grants", &h); code != 200 {
		t.Fatalf("история: %d", code)
	}
	if h.Total != 2 || len(h.Items) != 2 || h.Page != 1 || h.PageSize != 10 {
		t.Fatalf("история: %+v", h)
	}
	if h.Items[0].Amount != 5 || h.Items[0].Reason != "помощь группе" || h.Items[0].LessonID == nil || h.Items[1].Amount != 10 || h.Items[0].StudentName == "" {
		t.Fatalf("порядок и поля: %+v", h.Items)
	}
	var p2 struct {
		Items []any `json:"items"`
		Total int   `json:"total"`
		Page  int   `json:"page"`
	}
	if code := f.get(own, gp(f.gid)+"/point-grants?page=2&pageSize=1", &p2); code != 200 || p2.Total != 2 || p2.Page != 2 || len(p2.Items) != 1 {
		t.Fatalf("вторая страница: %d %+v", code, p2)
	}
	if code := f.get(f.token(f.center, &f.other), gp(f.gid)+"/point-grants", nil); code != 404 {
		t.Fatalf("чужая группа: %d", code)
	}
}
