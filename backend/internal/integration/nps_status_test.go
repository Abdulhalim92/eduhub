package integration_test

import (
	"context"
	"testing"
	"time"

	"github.com/line/eduhub-backend/internal/modules/identity"
	"github.com/line/eduhub-backend/internal/modules/nps"
	"github.com/line/eduhub-backend/pkg/apierr"
)

func TestNPSSubmittedThisMonthDushanbeBoundary(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	child := students[0]
	ctx := context.Background()
	now := time.Date(2026, 3, 31, 18, 0, 0, 0, time.UTC) // 23:00 31 марта по Душанбе
	svc := newNPS(db).WithClock(func() time.Time { return now })

	st, err := svc.Status(ctx, child, center)
	if err != nil || st.SubmittedThisMonth {
		t.Fatalf("до отправки должно быть false: %+v / %v", st, err)
	}

	// 01:00 1 апреля по Душанбе (20:00 UTC 31 марта): уже апрель.
	now = time.Date(2026, 3, 31, 20, 0, 0, 0, time.UTC)
	st, err = svc.Status(ctx, child, center)
	if err != nil || st.SubmittedThisMonth {
		t.Fatalf("апрель без оценки: %+v / %v", st, err)
	}
	res, err := svc.SubmitSelf(ctx, child, center, nps.SubmitRequest{Kind: nps.KindMonthly, Stars: 5})
	if err != nil || res.Period == nil || *res.Period != "2026-04" {
		t.Fatalf("период должен быть 2026-04 по Душанбе: %+v / %v", res, err)
	}
	st, err = svc.Status(ctx, child, center)
	if err != nil || !st.SubmittedThisMonth {
		t.Fatalf("после отправки должно быть true: %+v / %v", st, err)
	}

	// 23:59 30 апреля по Душанбе — ещё true; 00:00 1 мая — снова false.
	now = time.Date(2026, 4, 30, 18, 59, 0, 0, time.UTC)
	if st, err = svc.Status(ctx, child, center); err != nil || !st.SubmittedThisMonth {
		t.Fatalf("до конца апреля true: %+v / %v", st, err)
	}
	now = time.Date(2026, 4, 30, 19, 0, 0, 0, time.UTC)
	if st, err = svc.Status(ctx, child, center); err != nil || st.SubmittedThisMonth {
		t.Fatalf("с 1 мая false: %+v / %v", st, err)
	}
}

func TestNPSChildStatusGuardian(t *testing.T) {
	db, _ := freshDB(t)
	_, center, _, _, students := journalGroup(t, db)
	child := students[0]
	ctx := context.Background()
	idSvc, _ := newIdentity(db)
	g, err := idSvc.AttachGuardian(ctx, actor(), center, child, identity.AttachGuardianInput{Phone: "+992 90 777 00 03", Relation: "Отец"})
	if err != nil {
		t.Fatalf("привязка опекуна: %v", err)
	}
	svc := newNPS(db)
	if st, err := svc.ChildStatus(ctx, g.AccountID, child); err != nil || st.SubmittedThisMonth {
		t.Fatalf("до отправки false: %+v / %v", st, err)
	}
	if _, err := svc.SubmitChild(ctx, g.AccountID, child, nps.SubmitRequest{Kind: nps.KindMonthly, Stars: 4}); err != nil {
		t.Fatal(err)
	}
	if st, err := svc.ChildStatus(ctx, g.AccountID, child); err != nil || !st.SubmittedThisMonth {
		t.Fatalf("после отправки true: %+v / %v", st, err)
	}
	if _, err := svc.ChildStatus(ctx, g.AccountID+9999, child); asAPIError(t, err).Code != apierr.CodeNotFound {
		t.Fatalf("чужой родитель — NOT_FOUND, got %v", err)
	}
}
