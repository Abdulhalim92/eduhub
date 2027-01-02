package cabinet

import (
	"slices"
	"strings"
)

// weekdaysRange — подпись «понедельник–пятница» в готовых наборах и прежних данных.
var weekdaysRange = map[string][]int{"Пн–Пт": {0, 1, 2, 3, 4}, "Пн-Пт": {0, 1, 2, 3, 4}}

// groupDays возвращает дни занятий группы (CTR-GRP-010): из Days, а если их нет — из подписи Schedule.
// Результат — от одного до семи разных дней 0..6 по порядку Пн..Вс; ok=false — дни не заданы или неверны.
func groupDays(in GroupInput) ([]int, bool) {
	if in.Days != nil {
		return normalizeDays(in.Days)
	}
	return parseSchedule(in.Schedule)
}

// parseSchedule разбирает подписи дней через запятую: «Вт, Чт», «Пн–Пт», «Пн–Пт, Сб».
func parseSchedule(label string) ([]int, bool) {
	var days []int
	for part := range strings.SplitSeq(label, ",") {
		part = strings.TrimSpace(part)
		if r, ok := weekdaysRange[part]; ok {
			days = append(days, r...)
			continue
		}
		i := slices.Index(weekDays, part)
		if i < 0 {
			return nil, false
		}
		days = append(days, i)
	}
	return normalizeDays(days)
}

// normalizeDays — без повторов, по порядку Пн..Вс; пустой набор или день вне 0..6 — ok=false.
func normalizeDays(in []int) ([]int, bool) {
	out := make([]int, 0, len(in))
	for _, d := range in {
		if d < 0 || d >= len(weekDays) {
			return nil, false
		}
		if !slices.Contains(out, d) {
			out = append(out, d)
		}
	}
	slices.Sort(out)
	return out, len(out) > 0
}
