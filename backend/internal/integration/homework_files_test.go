package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/files"
	"github.com/line/eduhub-backend/internal/modules/homework"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Файлы онлайн-сдачи ДЗ (LRN-TCH-050, BR-058): ученик загружает до 3 файлов по 10 МБ
// (изображения, PDF, документы Office) в хранилище центра; приложить можно только свои загруженные файлы.
// Флаг задания acceptLate=false закрывает сдачу после срока.

func (e *hwEnv) upload(student int64, contentType string, size int64) int64 {
	e.t.Helper()
	fsvc := newFiles(e.db)
	up, err := fsvc.RequestStudentUpload(context.Background(), actor(), e.center, student,
		files.UploadRequest{Kind: "homework", ContentType: contentType, SizeBytes: size})
	if err != nil {
		e.t.Fatalf("запрос загрузки: %v", err)
	}
	if _, err := fsvc.ConfirmStudentUpload(context.Background(), actor(), e.center, student, up.FileID); err != nil {
		e.t.Fatalf("подтверждение загрузки: %v", err)
	}
	return up.FileID
}

func TestBR058_SubmitWithFiles(t *testing.T) {
	e := newHWEnv(t)
	ctx := context.Background()
	hw := e.create(homework.ModeOnline, ptrTime(e.now.Add(48*time.Hour)))
	f1 := e.upload(e.students[0], "image/jpeg", 3<<20)
	f2 := e.upload(e.students[0], "application/vnd.openxmlformats-officedocument.wordprocessingml.document", 1<<20)

	sub, err := e.svc.Submit(ctx, e.center, e.students[0], hw.ID, homework.SubmitRequest{FileIDs: []int64{f1, f2}})
	if err != nil || len(sub.FileIDs) != 2 {
		t.Fatalf("сдача с файлами: %+v / %v", sub, err)
	}
	// Преподаватель группы получает ссылку на файл сдачи.
	if url, err := e.svc.TeacherFileURL(ctx, e.center, e.tid, hw.ID, f1); err != nil || url == "" {
		t.Fatalf("ссылка на файл сдачи: %q / %v", url, err)
	}
	// Пересдача заменяет набор файлов.
	sub, err = e.svc.Submit(ctx, e.center, e.students[0], hw.ID, homework.SubmitRequest{Text: "Исправил", FileIDs: []int64{f2}})
	if err != nil || len(sub.FileIDs) != 1 || sub.FileIDs[0] != f2 {
		t.Fatalf("пересдача: %+v / %v", sub, err)
	}
	if _, err := e.svc.TeacherFileURL(ctx, e.center, e.tid, hw.ID, f1); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("файл, убранный из сдачи, преподавателю не выдаётся")
	}
}

func TestBR058_FileLimits(t *testing.T) {
	e := newHWEnv(t)
	ctx := context.Background()
	hw := e.create(homework.ModeOnline, ptrTime(e.now.Add(48*time.Hour)))
	ids := []int64{}
	for i := 0; i < 4; i++ {
		ids = append(ids, e.upload(e.students[0], "application/pdf", 1<<20))
	}
	_, err := e.svc.Submit(ctx, e.center, e.students[0], hw.ID, homework.SubmitRequest{FileIDs: ids})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["fileIds"] == "" {
		t.Fatalf("4 файла — ошибка поля fileIds, got %+v", ae)
	}
	// Файл другого ученика приложить нельзя.
	foreign := e.upload(e.students[1], "application/pdf", 1<<20)
	_, err = e.svc.Submit(ctx, e.center, e.students[0], hw.ID, homework.SubmitRequest{FileIDs: []int64{foreign}})
	if ae := asAPIError(t, err); ae.Code != apierr.CodeValidation || ae.Fields["fileIds"] == "" {
		t.Fatalf("чужой файл — ошибка поля fileIds, got %+v", ae)
	}
	fsvc := newFiles(e.db)
	if _, err := fsvc.RequestStudentUpload(ctx, actor(), e.center, e.students[0], files.UploadRequest{ContentType: "application/pdf", SizeBytes: 10<<20 + 1}); asAPIError(t, err).Fields["sizeBytes"] == "" {
		t.Fatal("больше 10 МБ — ошибка поля sizeBytes")
	}
	if _, err := fsvc.RequestStudentUpload(ctx, actor(), e.center, e.students[0], files.UploadRequest{ContentType: "video/mp4", SizeBytes: 1 << 20}); asAPIError(t, err).Fields["contentType"] == "" {
		t.Fatal("видео — недопустимый тип")
	}
	// Чужой файл ученик подтвердить не может.
	up, err := fsvc.RequestStudentUpload(ctx, actor(), e.center, e.students[1], files.UploadRequest{ContentType: "application/pdf", SizeBytes: 1 << 20})
	if err != nil {
		t.Fatal(err)
	}
	if _, err := fsvc.ConfirmStudentUpload(ctx, actor(), e.center, e.students[0], up.FileID); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatal("подтверждение чужого файла — NOT_FOUND")
	}
}

func TestBR058_AcceptLateFalse(t *testing.T) {
	e := newHWEnv(t)
	ctx := context.Background()
	no := false
	hw, err := e.svc.Create(ctx, e.center, e.tid, e.gid, homework.CreateRequest{Title: "Сочинение", Mode: homework.ModeOnline,
		Deadline: ptrTime(e.now.Add(time.Hour)), AcceptLate: &no})
	if err != nil || hw.AcceptLate {
		t.Fatalf("создание с запретом поздней сдачи: %+v / %v", hw, err)
	}
	e.now = e.now.Add(2 * time.Hour)
	_, err = e.submit(e.students[0], hw.ID, "Поздно")
	if asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("сдача после срока при запрете — CONFLICT, got %v", err)
	}
	// По умолчанию поздняя сдача принимается с пометкой.
	def := e.create(homework.ModeOnline, ptrTime(e.now.Add(-time.Hour)))
	if !def.AcceptLate {
		t.Fatal("по умолчанию acceptLate=true")
	}
	if sub, err := e.submit(e.students[0], def.ID, "Поздно, но можно"); err != nil || sub.Status != homework.StatusLate {
		t.Fatalf("поздняя сдача по умолчанию: %+v / %v", sub, err)
	}
}
