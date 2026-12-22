package auth

import (
	"testing"

	"golang.org/x/crypto/bcrypt"
)

func TestCheckPasswordMissingHashUsesDummyOfSameCost(t *testing.T) {
	const cost = 5
	s := NewService(nil, nil, nil, nil, cost)
	calls := 0
	var got []byte
	s.SetPasswordCompare(func(hash, password []byte) error {
		calls++
		got = hash
		return bcrypt.CompareHashAndPassword(hash, password)
	})
	if s.checkPassword(nil, "whatever") {
		t.Fatal("для отсутствующего хеша ожидался false")
	}
	if calls != 1 {
		t.Fatalf("сравнений: %d, ожидалось 1", calls)
	}
	c, err := bcrypt.Cost(got)
	if err != nil || c != cost {
		t.Fatalf("стоимость фиктивного хеша: %d, %v", c, err)
	}

	real, err := s.HashPassword("Pass12345")
	if err != nil {
		t.Fatal(err)
	}
	if !s.checkPassword(&real, "Pass12345") || s.checkPassword(&real, "bad") {
		t.Fatal("сравнение с реальным хешем работает неверно")
	}
}
