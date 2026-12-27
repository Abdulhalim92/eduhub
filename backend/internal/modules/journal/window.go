package journal

import "time"

// marksGrace — сколько после «Закончить урок» журнал занятия остаётся доступным для правок (BR-046).
const marksGrace = time.Hour

// MarksWindow определяет, принимает ли занятие отметки в момент now (BR-046), и до какого времени.
//   - не начато (StartedAt == nil): закрыто, until == nil;
//   - начато, не завершено: открыто, until == nil;
//   - завершено в ConductedAt: открыто, пока now < ConductedAt+1ч; until = ConductedAt+1ч.
//     Ровно в момент ConductedAt+1ч окно уже закрыто.
//
// Статус «Проведён» без ConductedAt (защитный случай) считается закрытым.
func MarksWindow(l Lesson, now time.Time) (open bool, until *time.Time) {
	if l.StartedAt == nil {
		return false, nil
	}
	if l.ConductedAt == nil {
		if l.Status == LessonConducted {
			return false, nil
		}
		return true, nil
	}
	u := l.ConductedAt.Add(marksGrace)
	return now.Before(u), &u
}
