package integration_test

import (
	"net/http"
	"strconv"
	"strings"
	"testing"
)

// CTR-GRP-010: дни занятий группы — любой набор дней недели от одного до семи.

func TestCTRGRP010_AnyWeekdays(t *testing.T) {
	h := newRolesHarness(t)
	ta := h.teacher("Учитель Дни")
	body := func(days string) string {
		return `{"name":"Группа дней","course":"Курс","branch":"Филиал А","teacherId":` + strconv.FormatInt(ta, 10) + days +
			`,"startTime":"10:00","durationMin":60,"capacity":10,"examDay":0,"price":0,"startsAt":"2026-01-01","endsAt":"2026-12-31"}`
	}
	type group struct {
		ID       int64  `json:"id"`
		Days     []int  `json:"days"`
		Schedule string `json:"schedule"`
	}
	code, resp := h.do(h.owner, http.MethodPost, h.base()+"/groups", body(`,"days":[1,3]`))
	if code != http.StatusOK {
		t.Fatalf("группа «Вт, Чт» сохраняется: %d %s", code, resp)
	}
	var g group
	decodeBody(t, resp, &g)
	if g.Schedule != "Вт, Чт" || len(g.Days) != 2 || g.Days[0] != 1 || g.Days[1] != 3 {
		t.Fatalf("дни группы: %+v", g)
	}
	path := h.base() + "/groups/" + strconv.FormatInt(g.ID, 10)
	// повторное сохранение с подписью из ответа (как делает форма) — тоже проходит, в том числе «Пн, Вт, Ср, Чт, Пт»
	for _, sched := range []string{"Вт, Чт", "Пн, Вт, Ср, Чт, Пт", "Пн–Пт", "Пн, Ср, Пт, Сб"} {
		if code, resp := h.do(h.owner, http.MethodPatch, path, body(`,"schedule":"`+sched+`"`)); code != http.StatusOK {
			t.Fatalf("сохранение с подписью %q: %d %s", sched, code, resp)
		}
	}
	// days важнее строки
	code, resp = h.do(h.owner, http.MethodPatch, path, body(`,"days":[6,0,6],"schedule":"Пн, Ср, Пт"`))
	decodeBody(t, resp, &g)
	if code != http.StatusOK || g.Schedule != "Пн, Вс" {
		t.Fatalf("days, повтор дня сворачивается, порядок Пн..Вс: %d %s", code, resp)
	}
	for name, days := range map[string]string{
		"пусто":         `,"days":[]`,
		"нет дней":      ``,
		"день вне 0..6": `,"days":[7]`,
		"неизвестный":   `,"schedule":"Пн, Xx"`,
	} {
		code, resp := h.do(h.owner, http.MethodPatch, path, body(days))
		if code != http.StatusBadRequest || !strings.Contains(string(resp), `"days"`) {
			t.Fatalf("%s: ждали 400 fields.days, получено %d %s", name, code, resp)
		}
	}
}
