package integration_test

import (
	"context"
	"testing"

	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/nps"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

func newNPS(db *gorm.DB) *nps.Service {
	return nps.NewService(nps.NewRepository(db))
}

func TestNPSSubmitAndDirectorView(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	child := students[0]
	ctx := context.Background()
	svc := newNPS(db)

	// Ученик ставит высокую ежемесячную оценку — тревоги нет.
	good, err := svc.SubmitSelf(ctx, child, center, nps.SubmitRequest{Kind: nps.KindMonthly, Stars: 5, Comment: "Всё отлично"})
	if err != nil || good.Alert || good.Period == nil {
		t.Fatalf("ежемесячная оценка 5: %+v / %v", good, err)
	}

	// Повтор ежемесячной за тот же месяц отклоняется (уникальность периода).
	if _, err := svc.SubmitSelf(ctx, child, center, nps.SubmitRequest{Kind: nps.KindMonthly, Stars: 4}); asAPIError(t, err).Code != apierr.CodeConflict {
		t.Fatalf("повтор monthly должен быть CONFLICT, got %v", err)
	}

	// Низкая оценка после пробного — тревожный сигнал директору (CTR-ANL-010).
	bad, err := svc.SubmitSelf(ctx, child, center, nps.SubmitRequest{Kind: nps.KindTrial, Stars: 2, Comment: "Слабо"})
	if err != nil || !bad.Alert || bad.Period != nil {
		t.Fatalf("пробная оценка 2: %+v / %v", bad, err)
	}

	// Некорректные данные: тип и диапазон звёзд.
	if _, err := svc.SubmitSelf(ctx, child, center, nps.SubmitRequest{Kind: "yearly", Stars: 5}); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("неизвестный kind — VALIDATION, got %v", err)
	}
	if _, err := svc.SubmitSelf(ctx, child, center, nps.SubmitRequest{Kind: nps.KindTrial, Stars: 6}); asAPIError(t, err).Code != apierr.CodeValidation {
		t.Fatalf("stars=6 — VALIDATION, got %v", err)
	}

	// Директор видит обе оценки, сводку и фильтр тревожных.
	list, err := svc.List(ctx, center, "", "", false, 1, 10)
	if err != nil || list.Total != 2 || list.Summary.Count != 2 || list.Summary.AlertCount != 1 {
		t.Fatalf("список директора: %+v / %v", list, err)
	}
	if list.Summary.Distribution[4] != 1 || list.Summary.Distribution[1] != 1 || list.Summary.AvgStars != 3.5 {
		t.Fatalf("сводка некорректна: %+v", list.Summary)
	}
	alerts, err := svc.List(ctx, center, "", "", true, 1, 10)
	if err != nil || alerts.Total != 1 || !alerts.Items[0].Alert {
		t.Fatalf("фильтр alertOnly: %+v / %v", alerts, err)
	}
}

func TestNPSParentRatesLinkedChildOnly(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	child := students[0]
	ctx := context.Background()

	idSvc, _ := newIdentity(db)
	g, err := idSvc.AttachGuardian(ctx, actor(), center, child, identity.AttachGuardianInput{Phone: "+992 90 777 00 02", Relation: "Отец"})
	if err != nil {
		t.Fatalf("привязка опекуна: %v", err)
	}
	svc := newNPS(db)

	// Родитель ставит оценку привязанному ребёнку.
	res, err := svc.SubmitChild(ctx, g.AccountID, child, nps.SubmitRequest{Kind: nps.KindTrial, Stars: 3})
	if err != nil || !res.Alert {
		t.Fatalf("оценка родителя: %+v / %v", res, err)
	}

	// К непривязанному ребёнку доступа нет.
	other := students[1]
	if _, err := svc.SubmitChild(ctx, g.AccountID, other, nps.SubmitRequest{Kind: nps.KindTrial, Stars: 5}); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("родитель не должен оценивать чужого ребёнка, got %v", err)
	}
}

func TestNPSIsolationBetweenCenters(t *testing.T) {
	db, _ := freshDB(t)
	_, centerA, _, _, studentsA := journalGroup(t, db)
	ctx := context.Background()
	svc := newNPS(db)

	if _, err := svc.SubmitSelf(ctx, studentsA[0], centerA, nps.SubmitRequest{Kind: nps.KindTrial, Stars: 4}); err != nil {
		t.Fatal(err)
	}

	// Второй центр со своим учеником и оценкой.
	seedStartPlan(t, db)
	centerB := makeCenter(t, db, "start", 0, 0, 0)
	cabB := newCabinet(db)
	studentB := addStudent(t, cabB, centerB, 90)
	if _, err := svc.SubmitSelf(ctx, studentB, centerB, nps.SubmitRequest{Kind: nps.KindTrial, Stars: 1}); err != nil {
		t.Fatal(err)
	}

	// Директор центра A видит только свою оценку.
	list, err := svc.List(ctx, centerA, "", "", false, 1, 10)
	if err != nil || list.Total != 1 || list.Items[0].StudentID != studentsA[0] {
		t.Fatalf("изоляция центров нарушена: %+v / %v", list, err)
	}
}
