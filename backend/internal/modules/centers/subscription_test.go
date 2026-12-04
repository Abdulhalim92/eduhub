package centers

import (
	"testing"
	"time"
)

// TestBR_034_SubscriptionStatePure — чистая функция состояния подписки: active → grace (7 дней) →
// read_only (30 дней) → suspended; бесплатный тариф (expires=nil) всегда active.
func TestBR_034_SubscriptionStatePure(t *testing.T) {
	expires := time.Date(2026, 6, 1, 0, 0, 0, 0, time.UTC)
	cases := []struct {
		name string
		now  time.Time
		want string
	}{
		{"до окончания", expires.AddDate(0, 0, -1), SubActive},
		{"ровно момент окончания", expires, SubGrace},
		{"внутри льготного срока", expires.AddDate(0, 0, graceDays-1), SubGrace},
		{"конец льготного срока → только чтение", expires.AddDate(0, 0, graceDays), SubReadOnly},
		{"внутри только чтения", expires.AddDate(0, 0, graceDays+readOnlyDays-1), SubReadOnly},
		{"по истечении только чтения → блокировка", expires.AddDate(0, 0, graceDays+readOnlyDays), SubSuspend},
	}
	for _, c := range cases {
		if got := SubscriptionState(&expires, c.now); got != c.want {
			t.Errorf("%s: SubscriptionState = %q, ожидалось %q", c.name, got, c.want)
		}
	}

	// Бесплатный тариф без срока окончания не истекает.
	if got := SubscriptionState(nil, time.Now()); got != SubActive {
		t.Errorf("expires=nil должно давать active, got %q", got)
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
