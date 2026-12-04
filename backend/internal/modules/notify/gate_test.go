package notify

import (
	"context"
	"testing"
)

func TestChannelEnabledGating(t *testing.T) {
	ctx := context.Background()
	c1 := int64(1)
	c2 := int64(2)

	s := &Service{}
	// Без гейта все каналы включены.
	if !s.channelEnabled(ctx, "sms", &c1) {
		t.Fatal("без гейта sms должен быть включён")
	}

	// Гейт включает sms только центру 1.
	s.SetGate(func(_ context.Context, centerID int64, kind string) bool {
		return kind == "sms" && centerID == 1
	})
	if !s.channelEnabled(ctx, "sms", &c1) {
		t.Fatal("sms центра 1 должен быть включён")
	}
	if s.channelEnabled(ctx, "sms", &c2) {
		t.Fatal("sms центра 2 должен быть выключен")
	}
	if !s.channelEnabled(ctx, "log", &c2) {
		t.Fatal("log не гейтируется — всегда включён")
	}
	if !s.channelEnabled(ctx, "sms", nil) {
		t.Fatal("платформенное уведомление (без центра) не гейтируется")
	}
}
