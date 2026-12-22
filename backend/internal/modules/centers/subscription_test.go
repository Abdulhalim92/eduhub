package centers

import (
	"testing"
	"time"
)

// TestBR_034_SubscriptionStatePure — чистая функция состояния подписки: active → grace (7 суток) →
// read_only (ещё 7 суток) → переход на «Старт». Границы: момент окончания входит в grace, момент
// expires+7 суток — уже read_only, момент expires+14 суток — срок перехода (DowngradeDue).
// Состояние «suspended» по сроку не наступает. Бесплатный тариф (expires=nil) всегда active.
func TestBR_034_SubscriptionStatePure(t *testing.T) {
	expires := time.Date(2026, 6, 1, 0, 0, 0, 0, time.UTC)
	cases := []struct {
		name    string
		now     time.Time
		want    string
		wantDue bool
	}{
		{"до окончания", expires.AddDate(0, 0, -1), SubActive, false},
		{"ровно момент окончания", expires, SubGrace, false},
		{"день 7: внутри льготного срока", expires.AddDate(0, 0, 7).Add(-time.Second), SubGrace, false},
		{"день 8: начало только чтения", expires.AddDate(0, 0, 7), SubReadOnly, false},
		{"день 14: конец только чтения", expires.AddDate(0, 0, 14).Add(-time.Second), SubReadOnly, false},
		{"день 15: срок перехода на Старт", expires.AddDate(0, 0, 14), SubReadOnly, true},
		{"через 60 суток не suspended", expires.AddDate(0, 0, 60), SubReadOnly, true},
	}
	for _, c := range cases {
		if got := SubscriptionState(&expires, c.now); got != c.want {
			t.Errorf("%s: SubscriptionState = %q, ожидалось %q", c.name, got, c.want)
		}
		if got := DowngradeDue(&expires, c.now); got != c.wantDue {
			t.Errorf("%s: DowngradeDue = %v, ожидалось %v", c.name, got, c.wantDue)
		}
	}

	// Бесплатный тариф без срока окончания не истекает.
	if got := SubscriptionState(nil, time.Now()); got != SubActive {
		t.Errorf("expires=nil должно давать active, got %q", got)
	}
	if DowngradeDue(nil, time.Now()) {
		t.Error("expires=nil: перехода быть не должно")
	}
}

// TestBR_034_CenterWritable — центр доступен для записи только при активной подписке (active/grace)
// и статусе не «blocked».
func TestBR_034_CenterWritable(t *testing.T) {
	cases := []struct {
		status, sub string
		want        bool
	}{
		{"active", SubActive, true},
		{"active", SubGrace, true},
		{"active", SubReadOnly, false},
		{"active", SubSuspend, false},
		{"blocked", SubActive, false},
		{"blocked", SubGrace, false},
	}
	for _, c := range cases {
		if got := CenterWritable(c.status, c.sub); got != c.want {
			t.Errorf("CenterWritable(%q,%q)=%v, ожидалось %v", c.status, c.sub, got, c.want)
		}
	}
}
