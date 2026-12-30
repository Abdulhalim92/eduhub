// Package achievements — достижения учеников по итогам календарного месяца в группе (LRN-PRN-050, BR-052).
// Выдаются только системой по данным журнала, тестов и домашних заданий; вручную не выдаются и не отзываются.
package achievements

// Виды достижений.
const (
	KindBestGrade    = "best_grade"    // наивысший средний балл журнала
	KindBestTests    = "best_tests"    // наивысший средний процент по тестам
	KindBestExams    = "best_exams"    // наивысший средний процент по тестам с пометкой «Экзамен»
	KindNoAbsences   = "no_absences"   // ни одного пропуска без причины при хотя бы одной отметке
	KindBestHomework = "best_homework" // наибольшая доля домашних заданий, сданных вовремя
)

// kinds — порядок расчёта; best — побеждают лучшие (с равенством), иначе все, кто выполнил условие.
var kinds = []struct {
	kind string
	best bool
}{
	{KindBestGrade, true}, {KindBestTests, true}, {KindBestExams, true}, {KindNoAbsences, false}, {KindBestHomework, true},
}

var titles = map[string]string{
	KindBestGrade: "Лучший в группе", KindBestTests: "Лучший по тестам", KindBestExams: "Лучший на экзаменах",
	KindNoAbsences: "Без пропусков", KindBestHomework: "Лучший по домашним заданиям",
}

// scoreRow — показатель ученика за период.
type scoreRow struct {
	StudentID int64   `gorm:"column:student_id"`
	Value     float64 `gorm:"column:value"`
}

// achievementRow — достижение с названиями группы и ученика.
type achievementRow struct {
	Kind        string  `gorm:"column:kind"`
	Period      string  `gorm:"column:period"`
	GroupID     int64   `gorm:"column:group_id"`
	GroupName   string  `gorm:"column:group_name"`
	StudentID   int64   `gorm:"column:student_id"`
	StudentName string  `gorm:"column:student_name"`
	Value       float64 `gorm:"column:value"`
}
