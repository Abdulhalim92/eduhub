package access

import (
	"context"
	"testing"
)

func i64(v int64) *int64 { return &v }

func TestBR038_ScopeAllowsBranch(t *testing.T) {
	tests := []struct {
		name   string
		scope  Scope
		branch *int64
		want   bool
	}{
		{"owner sees any branch", Scope{CenterID: 1, Role: "owner"}, i64(7), true},
		{"owner sees branchless", Scope{CenterID: 1, Role: "center_admin"}, nil, true},
		{"admin own branch", Scope{CenterID: 1, Role: "admin", BranchID: i64(7)}, i64(7), true},
		{"admin foreign branch", Scope{CenterID: 1, Role: "admin", BranchID: i64(7)}, i64(8), false},
		{"admin branchless object", Scope{CenterID: 1, Role: "admin", BranchID: i64(7)}, nil, false},
		{"cashier foreign branch", Scope{CenterID: 1, Role: "cashier", BranchID: i64(7)}, i64(8), false},
		{"restricted without branch fails closed", Scope{CenterID: 1, Role: "cashier"}, i64(7), false},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			if got := tc.scope.AllowsBranch(tc.branch); got != tc.want {
				t.Fatalf("AllowsBranch=%v, want %v", got, tc.want)
			}
		})
	}
}

func TestBR038_ScopeContext(t *testing.T) {
	if _, ok := From(context.Background()); ok {
		t.Fatal("пустой контекст не несёт scope")
	}
	ctx := With(context.Background(), Scope{CenterID: 3, Role: "admin", BranchID: i64(2)})
	s, ok := From(ctx)
	if !ok || s.CenterID != 3 || !s.Restricted() {
		t.Fatalf("scope из контекста: %+v ok=%v", s, ok)
	}
	if got := BranchFilter(ctx); got == nil || *got != 2 {
		t.Fatalf("BranchFilter=%v, want 2", got)
	}
	if got := BranchFilter(context.Background()); got != nil {
		t.Fatalf("без scope фильтра нет, got %v", got)
	}
}
