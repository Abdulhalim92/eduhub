package student

import (
	"encoding/json"
	"time"

	"github.com/line/eduhub-backend/internal/modules/journal"
	"github.com/line/eduhub-backend/pkg/money"
)

// GroupSummary — сводка группы ученика.
type GroupSummary struct {
	ID     int64  `json:"id"`
	Name   string `json:"name"`
	Course string `json:"course"`
	// CourseID — прикреплённый курс группы (BR-042): по нему ученик и родитель оценивают курс (BR-051); null — курса нет.
	CourseID *int64 `json:"courseId"`
	// CourseTitle — название прикреплённого курса; пусто — курса нет.
	CourseTitle string `json:"courseTitle"`
	Branch      string `json:"branch"`
	Schedule    string `json:"schedule"`
	StartTime   string `json:"startTime"`
	DurationMin int    `json:"durationMin"`
	Teacher     string `json:"teacher"`
}

// ScheduleResponse — расписание ученика с краткой справкой о группе.
type ScheduleResponse struct {
	Group   *GroupSummary `json:"group"`
	Lessons LessonsRange  `json:"lessons"`
}

// LessonsRange — занятия группы в диапазоне с отметками посещаемости самого ученика.
type LessonsRange struct {
	GroupID int64          `json:"groupId"`
	From    string         `json:"from"`
	To      string         `json:"to"`
	Slots   []ScheduleSlot `json:"slots"`
}

// ScheduleSlot — слот расписания; attendance: present | late | absent | excused | null (нет отметки или занятие в будущем).
type ScheduleSlot struct {
	journal.LessonSlot
	Attendance *string `json:"attendance"`
	// Topic — тема занятия; видна только после «Начать урок» (BR-059), иначе null.
	Topic *string `json:"topic"`
}

// MaterialsResponse — программа курса группы (дерево модулей/уроков/материалов, без скачивания).
type MaterialsResponse struct {
	Course  string          `json:"course"`
	Program json.RawMessage `json:"program"`
}

// TestListItem — тест в списке ученика.
type TestListItem struct {
	ID          int64      `json:"id"`
	Title       string     `json:"title"`
	Questions   int        `json:"questions"`          // вопросов в попытке
	ScorePct    *int       `json:"scorePct,omitempty"` // лучший результат (BR-048)
	SubmittedAt *time.Time `json:"submittedAt,omitempty"`
	TestAttemptsInfo
}

// TestAttemptsInfo — попытки и проходной балл теста для ученика (BR-048); MaxAttempts = 0 — без ограничений.
type TestAttemptsInfo struct {
	AttemptsUsed int        `json:"attemptsUsed"`
	MaxAttempts  int        `json:"maxAttempts"`
	PassPct      *int       `json:"passPct"`
	Passed       *bool      `json:"passed"`
	Deadline     *time.Time `json:"deadline"`
}

// AttemptDTO — попытка ученика с вопросами без эталонов.
type AttemptDTO struct {
	ID        int64          `json:"id"`
	Questions []QuestionView `json:"questions"`
}

// QuestionView — вопрос без правильного ответа (ученику его не показываем).
type QuestionView struct {
	Type    string   `json:"type"` // single | multi | short (BR-048)
	Text    string   `json:"text"`
	Options []string `json:"options"`
}

// TestDetailResponse — тест для прохождения (без правильных ответов) и результат ученика.
type TestDetailResponse struct {
	ID          int64          `json:"id"`
	Title       string         `json:"title"`
	Questions   []QuestionView `json:"questions"` // вопросы теста без случайного набора; при drawCount — []
	ScorePct    *int           `json:"scorePct,omitempty"`
	SubmittedAt *time.Time     `json:"submittedAt,omitempty"`
	DrawCount   *int           `json:"drawCount"`
	Attempt     *AttemptDTO    `json:"attempt"` // незавершённая попытка или null
	TestAttemptsInfo
}

// AchievementDTO — запись истории баллов; amount со знаком (начисление +, списание −).
type AchievementDTO struct {
	Kind   string    `json:"kind"` // grant | spend | burn
	Amount int       `json:"amount"`
	Reason string    `json:"reason"`
	At     time.Time `json:"at"`
}

// PointsResponse — витрина баллов: баланс и история начислений.
type PointsResponse struct {
	Balance      int              `json:"balance"`
	Achievements []AchievementDTO `json:"achievements"`
}

// ReceiptDTO — электронный чек ученика.
type ReceiptDTO struct {
	ID         int64        `json:"id"`
	ReceiptNo  string       `json:"receiptNo"`
	Purpose    string       `json:"purpose"`
	Amount     money.Somoni `json:"amount"`
	Discount   money.Somoni `json:"discount"`
	Final      money.Somoni `json:"final"`
	Method     string       `json:"method"`
	Lessons    int          `json:"lessons"`
	Status     string       `json:"status"`
	CreatedAt  time.Time    `json:"createdAt"`
	RefundedAt *time.Time   `json:"refundedAt,omitempty"`
}

// FinanceResponse — остаток оплаченных уроков, баллы и архив чеков ученика.
type FinanceResponse struct {
	Coin        int          `json:"coin"`
	LessonsPaid int          `json:"lessonsPaid"`
	Receipts    []ReceiptDTO `json:"receipts"`
}
