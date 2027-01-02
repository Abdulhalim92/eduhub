package journal

import (
	"context"
	"hash/fnv"
	"log/slog"
	"strconv"
	"strings"

	"github.com/line/eduhub-backend/internal/modules/notify"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// commentMaxLen — предел текста комментария к отметке в знаках (BR-063).
const commentMaxLen = 500

// remarkTags — теги-замечания (BR-063): по новому замечанию центр получает сигнал. Теги хранятся текстом
// по-русски, как их ставят клиенты.
var remarkTags = map[string]bool{
	"Мешал на уроке":       true,
	"Не делал ДЗ":          true,
	"Отвлекался (телефон)": true,
	"Без тетради":          true,
	"Ушёл раньше":          true,
}

// Notifier — доставка уведомлений (модуль notify).
type Notifier interface {
	Notify(ctx context.Context, req notify.Request) (notify.NotificationDTO, error)
}

// SetNotifier подключает уведомления о комментариях и замечаниях (BR-063); без него они не отправляются.
func (s *Service) SetNotifier(n Notifier) { s.notifier = n }

// splitTags — «a, b, c» → список без пустых и повторов, в исходном порядке.
func splitTags(raw string) []string {
	var out []string
	seen := map[string]bool{}
	for _, t := range strings.Split(raw, ",") {
		t = strings.TrimSpace(t)
		if t != "" && !seen[t] {
			seen[t] = true
			out = append(out, t)
		}
	}
	return out
}

// newRemarks — теги-замечания, которых не было в прежних тегах отметки.
func newRemarks(prev, cur string) []string {
	had := map[string]bool{}
	for _, t := range splitTags(prev) {
		had[t] = true
	}
	var out []string
	for _, t := range splitTags(cur) {
		if remarkTags[t] && !had[t] {
			out = append(out, t)
		}
	}
	return out
}

// commentNotice — нужно ли уведомить родителя: комментарий (теги или текст) изменился и не пуст.
func commentNotice(prevTags, prevText, tags, text string) bool {
	cur, prev := strings.Join(splitTags(tags), ","), strings.Join(splitTags(prevTags), ",")
	if cur == "" && text == "" {
		return false
	}
	return cur != prev || text != prevText
}

// validateComment проверяет длину текста комментария (BR-063).
func validateComment(text string) error {
	if len([]rune(text)) > commentMaxLen {
		return apierr.Field("Комментарий — не длиннее 500 знаков", "comment", "До 500 знаков")
	}
	return nil
}

// commentEvent — что отправить после сохранения отметки одного ученика.
type commentEvent struct {
	attendanceID, studentID int64
	tags, text              string
	notifyParents           bool
	remarks                 []string
}

// newCommentEvent сравнивает прежнюю и новую отметку; ok=false — отправлять нечего.
func newCommentEvent(prev *Attendance, cur Attendance) (commentEvent, bool) {
	var prevTags, prevText string
	if prev != nil {
		prevTags, prevText = prev.Tags, prev.Comment
	}
	ev := commentEvent{attendanceID: cur.ID, studentID: cur.StudentID, tags: cur.Tags, text: cur.Comment,
		notifyParents: commentNotice(prevTags, prevText, cur.Tags, cur.Comment), remarks: newRemarks(prevTags, cur.Tags)}
	return ev, ev.notifyParents || len(ev.remarks) > 0
}

// sendCommentEvents рассылает уведомления родителям и сигналы центру после коммита отметок (BR-063).
// Ошибка доставки сохранение не отменяет: только лог без текста комментария и персональных данных.
func (s *Service) sendCommentEvents(ctx context.Context, centerID int64, lesson Lesson, events []commentEvent) {
	if s.notifier == nil || len(events) == 0 {
		return
	}
	info, err := s.repo.LessonNoticeInfo(ctx, centerID, lesson.GroupID)
	if err != nil {
		slog.ErrorContext(ctx, "journal: comment notice info", "center_id", centerID, "lesson_id", lesson.ID, "err", err)
		return
	}
	date := lesson.Date.Format("02.01.2006")
	cid := centerID
	for _, ev := range events {
		name, err := s.repo.StudentName(ctx, centerID, ev.studentID)
		if err != nil {
			slog.ErrorContext(ctx, "journal: comment student", "center_id", centerID, "lesson_id", lesson.ID, "err", err)
			continue
		}
		if ev.notifyParents {
			text := strings.Join(nonEmpty(strings.Join(splitTags(ev.tags), ", "), ev.text), ". ")
			key := "journal_comment:" + strconv.FormatInt(ev.attendanceID, 10) + ":" + contentHash(ev.tags, ev.text)
			s.notifyAll(ctx, s.repo.GuardianAccounts, centerID, ev.studentID, key, notify.Request{CenterID: &cid, Channel: "log",
				Template: "journal.comment", Data: map[string]string{"student": name, "group": info.GroupName, "date": date, "text": text}})
		}
		if len(ev.remarks) > 0 {
			key := "journal_remark:" + strconv.FormatInt(ev.attendanceID, 10) + ":" + contentHash(strings.Join(ev.remarks, ","), "")
			staff := func(ctx context.Context, centerID, _ int64) ([]int64, error) {
				return s.repo.CenterSignalAccounts(ctx, centerID, info.BranchID)
			}
			s.notifyAll(ctx, staff, centerID, ev.studentID, key, notify.Request{CenterID: &cid, Channel: "log",
				Template: "journal.remark", Data: map[string]string{"student": name, "group": info.GroupName, "date": date,
					"remarks": strings.Join(ev.remarks, ", ")}})
		}
	}
}

// notifyAll отправляет запрос каждому получателю; ключ события уникален для пары «событие — аккаунт».
func (s *Service) notifyAll(ctx context.Context, recipients func(context.Context, int64, int64) ([]int64, error),
	centerID, studentID int64, key string, req notify.Request) {
	accounts, err := recipients(ctx, centerID, studentID)
	if err != nil {
		slog.ErrorContext(ctx, "journal: notice recipients", "center_id", centerID, "template", req.Template, "err", err)
		return
	}
	for _, acc := range accounts {
		req.AccountID = acc
		req.EventKey = key + ":" + strconv.FormatInt(acc, 10)
		if _, err := s.notifier.Notify(ctx, req); err != nil {
			slog.ErrorContext(ctx, "journal: notice", "center_id", centerID, "template", req.Template, "err", err)
		}
	}
}

// contentHash — короткий отпечаток содержания для ключа события: то же содержание не отправляется повторно.
func contentHash(tags, text string) string {
	h := fnv.New64a()
	_, _ = h.Write([]byte(strings.Join(splitTags(tags), ",") + "\x00" + text))
	return strconv.FormatUint(h.Sum64(), 36)
}

func nonEmpty(parts ...string) []string {
	out := parts[:0]
	for _, p := range parts {
		if p != "" {
			out = append(out, p)
		}
	}
	return out
}
