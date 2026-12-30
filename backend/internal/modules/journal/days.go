// Дни недели расписания групп.

package journal

import (
	"strconv"
	"strings"
)

// parseDays разбирает CSV дней недели («0,2,4») в срез индексов.
func parseDays(csv string) []int {
	csv = strings.TrimSpace(csv)
	if csv == "" {
		return nil
	}
	parts := strings.Split(csv, ",")
	out := make([]int, 0, len(parts))
	for _, p := range parts {
		if n, err := strconv.Atoi(strings.TrimSpace(p)); err == nil {
			out = append(out, n)
		}
	}
	return out
}

func containsInt(xs []int, v int) bool {
	for _, x := range xs {
		if x == v {
			return true
		}
	}
	return false
}

// weekdayIndex — индекс дня недели 0..6 (Пн..Вс) для даты.
func weekdayIndex(wd int) int {
	// time.Weekday: Sunday=0..Saturday=6 → Пн=0..Вс=6.
	return (wd + 6) % 7
}
