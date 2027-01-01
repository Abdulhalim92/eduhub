package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/internal/modules/files"
	"github.com/line/eduhub-backend/internal/modules/homework"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/httpx"
)

// Список ДЗ ученика и ребёнка (BR-047): фильтр show и серверный порядок; файлы своей сдачи с именем и ссылкой (BR-058).

func (e *hwEnv) studentUpload(student int64, name string) int64 {
	e.t.Helper()
	fs := newFiles(e.db)
	actor := audit.Actor{Name: "Ученик", Role: "student", UID: student}
	up, err := fs.RequestStudentUpload(context.Background(), actor, e.center, student, files.UploadRequest{Name: name, ContentType: "application/pdf", SizeBytes: 100})
	if err != nil {
		e.t.Fatalf("запрос загрузки: %v", err)
	}
	if _, err := fs.ConfirmStudentUpload(context.Background(), actor, e.center, student, up.FileID); err != nil {
		e.t.Fatalf("подтверждение загрузки: %v", err)
	}
	return up.FileID
}

func (e *hwEnv) list(student int64, show string) homework.HomeworkListResponse {
	e.t.Helper()
	res, err := e.svc.StudentList(context.Background(), e.center, student, httpx.Page{Page: 1, PageSize: 10}, show)
	if err != nil {
		e.t.Fatalf("список (%q): %v", show, err)
	}
	return res
}

func titles(res homework.HomeworkListResponse) []string {
	out := []string{}
	for _, h := range res.Items {
		out = append(out, h.Title)
	}
	return out
}

func (e *hwEnv) createTitled(title, mode string, deadline *time.Time) int64 {
	e.t.Helper()
	hw, err := e.svc.Create(context.Background(), e.center, e.tid, e.gid, homework.CreateRequest{Title: title, Mode: mode, Deadline: deadline})
	if err != nil {
		e.t.Fatalf("создание ДЗ %q: %v", title, err)
	}
	return hw.ID
}

func TestBR047_StudentListFilterAndOrder(t *testing.T) {
	e := newHWEnv(t)
	st := e.students[0]
	e.createTitled("Дальний срок", homework.ModeOnline, ptrTime(e.now.Add(72*time.Hour)))
	e.createTitled("Ближний срок", homework.ModeOnline, ptrTime(e.now.Add(24*time.Hour)))
	e.createTitled("На занятии", homework.ModeTeacherMark, nil)
	sent := e.createTitled("Сдано", homework.ModeOnline, ptrTime(e.now.Add(48*time.Hour)))
	done := e.createTitled("Проверено", homework.ModeOnline, ptrTime(e.now.Add(48*time.Hour)))
	for _, id := range []int64{sent, done} {
		if _, err := e.submit(st, id, "ответ"); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := e.svc.Review(context.Background(), e.center, e.tid, done, st, homework.ReviewRequest{Grade: ptrInt(4)}); err != nil {
		t.Fatal(err)
	}

	all := e.list(st, "")
	want := []string{"Ближний срок", "Дальний срок", "На занятии", "Сдано", "Проверено"}
	if got := titles(all); len(got) != len(want) || got[0] != want[0] || got[1] != want[1] || got[2] != want[2] || got[3] != want[3] || got[4] != want[4] {
		t.Fatalf("порядок: %v, ждали %v", got, want)
	}
	if all.Counts == nil || *all.Counts != (homework.HomeworkCounts{All: 5, Todo: 3, Review: 1, Done: 1}) {
		t.Fatalf("счётчики: %+v", all.Counts)
	}
	if got := titles(e.list(st, "todo")); len(got) != 3 || got[0] != "Ближний срок" {
		t.Fatalf("сделать: %v", got)
	}
	if r := e.list(st, "review"); r.Total != 1 || r.Items[0].Title != "Сдано" || r.Counts.All != 5 {
		t.Fatalf("на проверке: total=%d %v", r.Total, titles(r))
	}
	if got := titles(e.list(st, "done")); len(got) != 1 || got[0] != "Проверено" {
		t.Fatalf("проверено: %v", got)
	}
	_, err := e.svc.StudentList(context.Background(), e.center, st, httpx.Page{Page: 1, PageSize: 10}, "archive")
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["show"] == "" {
		t.Fatalf("неизвестный show: %+v", ae)
	}
	// у другого ученика то же задание ещё «сделать»: группа считается по его сдаче
	if r := e.list(e.students[1], "todo"); r.Total != 5 {
		t.Fatalf("другой ученик, сделать: %d", r.Total)
	}
}

func TestBR058_SubmissionFilesNamedAndDownloadable(t *testing.T) {
	e := newHWEnv(t)
	st, other := e.students[0], e.students[1]
	hw := e.createTitled("С файлом", homework.ModeOnline, ptrTime(e.now.Add(24*time.Hour)))
	fid := e.studentUpload(st, "../папка/Решение\x00 задачи.pdf")
	if _, err := e.svc.Submit(context.Background(), e.center, st, hw, homework.SubmitRequest{Text: "см. файл", FileIDs: []int64{fid}}); err != nil {
		t.Fatal(err)
	}
	my := e.list(st, "").Items[0].My
	if len(my.Files) != 1 || my.Files[0].ID != fid || my.Files[0].Name != "Решение задачи.pdf" || my.Files[0].ContentType != "application/pdf" || my.Files[0].SizeBytes != 100 {
		t.Fatalf("файлы сдачи: %+v", my.Files)
	}
	if url, err := e.svc.StudentFileURL(context.Background(), e.center, st, hw, fid); err != nil || url == "" {
		t.Fatalf("ссылка на свой файл: %q %v", url, err)
	}
	if _, err := e.svc.StudentFileURL(context.Background(), e.center, other, hw, fid); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужой файл: %v", err)
	}
	loose := e.studentUpload(st, "")
	if _, err := e.svc.StudentFileURL(context.Background(), e.center, st, hw, loose); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("файл не из сдачи: %v", err)
	}
	// преподаватель видит те же имена в очереди проверки
	subs, err := e.svc.Submissions(context.Background(), e.center, e.tid, hw)
	if err != nil {
		t.Fatal(err)
	}
	for _, s := range subs {
		if s.StudentID == st && (len(s.Files) != 1 || s.Files[0].Name != "Решение задачи.pdf") {
			t.Fatalf("файлы у преподавателя: %+v", s.Files)
		}
	}
}
