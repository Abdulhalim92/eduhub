package integration_test

import (
	"encoding/json"
	"strconv"
	"strings"
	"testing"
)

// commentFixture — занятие группы начато (окно отметок открыто, BR-046), у первого ученика активный родитель
// (мать) и отозванный (отец) из statsFixture. Группа в филиале A; администраторы: без филиала, филиала A,
// филиала B и отозванный — сигнал получают владелец, администратор без филиала и администратор филиала A.
type commentFixture struct {
	*statsFixture
	tok                                   string
	mother, owner, adminAll, adminA, admB int64
	adminRevoked                          int64
}

func newCommentFixture(t *testing.T) *commentFixture {
	t.Helper()
	f := &commentFixture{statsFixture: newStatsFixture(t)}
	f.tok = f.token(f.center, &f.tid)
	f.db.Raw("SELECT account_id FROM student_guardians WHERE student_id = ? AND status = 'active'", f.s1).Scan(&f.mother)

	var brA, brB int64
	f.db.Raw("INSERT INTO branches (center_id, name) VALUES (?, 'Филиал A') RETURNING id", f.center).Scan(&brA)
	f.db.Raw("INSERT INTO branches (center_id, name) VALUES (?, 'Филиал B') RETURNING id", f.center).Scan(&brB)
	f.exec("UPDATE groups SET branch_id = ? WHERE id = ?", brA, f.gid)

	member := func(phone, role, status string, branch *int64) int64 {
		id := f.account(phone, "Сотрудник "+phone[len(phone)-3:])
		f.exec("INSERT INTO memberships (account_id, tenant_id, role, status, branch_id) VALUES (?, ?, ?, ?, ?)", id, f.center, role, status, branch)
		return id
	}
	f.owner = member("+992900778001", "owner", "active", nil)
	f.adminAll = member("+992900778002", "admin", "active", nil)
	f.adminA = member("+992900778003", "admin", "active", &brA)
	f.admB = member("+992900778004", "admin", "active", &brB)
	f.adminRevoked = member("+992900778005", "admin", "revoked", nil)

	if code, body := f.call(f.tok, "POST", lp(f.teacherEnv.lesson)+"/start", ""); code != 200 {
		t.Fatalf("начать урок: %d %s", code, body)
	}
	return f
}

// mark сохраняет отметку первого ученика с тегами и комментарием.
func (f *commentFixture) mark(tags, comment string) (int, string) {
	f.t.Helper()
	entry, _ := json.Marshal(map[string]any{"studentId": f.s1, "status": "present", "tags": tags, "comment": comment})
	return f.call(f.tok, "PUT", lp(f.teacherEnv.lesson)+"/attendance", `{"entries":[`+string(entry)+`]}`)
}

// notes — тексты уведомлений аккаунта по шаблону.
func (f *commentFixture) notes(account int64, template string) []string {
	f.t.Helper()
	var out []string
	if err := f.db.Raw("SELECT body FROM notifications WHERE account_id = ? AND template_key = ? ORDER BY id", account, template).Scan(&out).Error; err != nil {
		f.t.Fatal(err)
	}
	return out
}

func TestBR063_CommentLength(t *testing.T) {
	f := newCommentFixture(t)
	code, body := f.mark("", strings.Repeat("я", 501))
	if code != 400 || !strings.Contains(body, `"comment"`) {
		t.Fatalf("501 знак: %d %s", code, body)
	}
	if code, body := f.mark("", strings.Repeat("я", 500)); code != 200 {
		t.Fatalf("500 знаков: %d %s", code, body)
	}
	var d struct {
		Students []struct {
			StudentID int64  `json:"studentId"`
			Comment   string `json:"comment"`
		} `json:"students"`
	}
	if code := f.get(f.tok, lp(f.teacherEnv.lesson), &d); code != 200 {
		t.Fatalf("занятие: %d", code)
	}
	for _, s := range d.Students {
		if s.StudentID == f.s1 && len([]rune(s.Comment)) != 500 {
			t.Fatalf("комментарий в журнале: %d знаков", len([]rune(s.Comment)))
		}
	}
}

func TestBR063_ParentNotifiedOnChange(t *testing.T) {
	f := newCommentFixture(t)
	if code, body := f.mark("Активен на уроке", "Молодец, хорошо решал задачи"); code != 200 {
		t.Fatalf("сохранение: %d %s", code, body)
	}
	got := f.notes(f.mother, "journal.comment")
	if len(got) != 1 || !strings.Contains(got[0], "Молодец, хорошо решал задачи") || !strings.Contains(got[0], "Группа А") {
		t.Fatalf("уведомление матери: %q", got)
	}
	var father int64
	f.db.Raw("SELECT account_id FROM student_guardians WHERE student_id = ? AND status = 'revoked'", f.s1).Scan(&father)
	if n := f.notes(father, "journal.comment"); len(n) != 0 {
		t.Fatalf("отозванный опекун получил уведомление: %q", n)
	}

	// повтор без изменений — второго уведомления нет
	if code, _ := f.mark("Активен на уроке", "Молодец, хорошо решал задачи"); code != 200 {
		t.Fatal("повтор")
	}
	if n := f.notes(f.mother, "journal.comment"); len(n) != 1 {
		t.Fatalf("повтор без изменений дал уведомление: %d", len(n))
	}
	// изменённый текст — новое уведомление
	if code, _ := f.mark("Активен на уроке", "Отлично поработал"); code != 200 {
		t.Fatal("изменение")
	}
	if n := f.notes(f.mother, "journal.comment"); len(n) != 2 || !strings.Contains(n[1], "Отлично поработал") {
		t.Fatalf("после изменения: %q", n)
	}
	// очищенный комментарий — уведомления нет
	if code, _ := f.mark("", ""); code != 200 {
		t.Fatal("очистка")
	}
	if n := f.notes(f.mother, "journal.comment"); len(n) != 2 {
		t.Fatalf("очистка дала уведомление: %d", len(n))
	}
	// центр без замечаний сигнала не получает
	if n := f.notes(f.owner, "journal.remark"); len(n) != 0 {
		t.Fatalf("сигнал без замечания: %q", n)
	}
}

func TestBR063_RemarkSignalsCenter(t *testing.T) {
	f := newCommentFixture(t)
	if code, body := f.mark("Активен на уроке, Мешал на уроке", ""); code != 200 {
		t.Fatalf("сохранение: %d %s", code, body)
	}
	for name, acc := range map[string]int64{"владелец": f.owner, "админ без филиала": f.adminAll, "админ филиала A": f.adminA} {
		n := f.notes(acc, "journal.remark")
		if len(n) != 1 || !strings.Contains(n[0], "Мешал на уроке") || strings.Contains(n[0], "Активен на уроке") {
			t.Fatalf("%s: %q", name, n)
		}
	}
	for name, acc := range map[string]int64{"админ филиала B": f.admB, "отозванный админ": f.adminRevoked} {
		if n := f.notes(acc, "journal.remark"); len(n) != 0 {
			t.Fatalf("%s получил сигнал: %q", name, n)
		}
	}
	// то же замечание и новый текст: родителю — уведомление, центру — без второго сигнала
	if code, _ := f.mark("Активен на уроке, Мешал на уроке", "Поговорите дома"); code != 200 {
		t.Fatal("повтор замечания")
	}
	if n := f.notes(f.owner, "journal.remark"); len(n) != 1 {
		t.Fatalf("повтор того же замечания: %d сигналов", len(n))
	}
	// добавлено новое замечание — новый сигнал только о нём
	if code, _ := f.mark("Активен на уроке, Мешал на уроке, Без тетради", "Поговорите дома"); code != 200 {
		t.Fatal("новое замечание")
	}
	n := f.notes(f.owner, "journal.remark")
	if len(n) != 2 || !strings.Contains(n[1], "Без тетради") || strings.Contains(n[1], "Мешал на уроке") {
		t.Fatalf("новое замечание: %q", n)
	}
}

func TestBR063_ClosedWindowNoNotifications(t *testing.T) {
	f := newCommentFixture(t)
	// занятие не начато — отметки отклоняются (BR-046), уведомлений и сигналов нет
	closed := f.lessons[0]
	f.exec("UPDATE lessons SET started_at = NULL, status = 'planned' WHERE id = ?", closed)
	entry := `{"entries":[{"studentId":` + strconv.FormatInt(f.s1, 10) + `,"status":"present","tags":"Мешал на уроке","comment":"текст"}]}`
	if code, _ := f.call(f.tok, "PUT", lp(closed)+"/attendance", entry); code != 409 {
		t.Fatalf("вне окна: %d", code)
	}
	if n := f.notes(f.mother, "journal.comment"); len(n) != 0 {
		t.Fatalf("уведомление вне окна: %q", n)
	}
	if n := f.notes(f.owner, "journal.remark"); len(n) != 0 {
		t.Fatalf("сигнал вне окна: %q", n)
	}
}
