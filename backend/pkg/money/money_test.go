package money

import (
	"encoding/json"
	"errors"
	"testing"
)

func TestParseSomoni(t *testing.T) {
	ok := map[string]int64{
		"0": 0, "0.01": 1, "52.5": 5250, "52.50": 5250, "1000000": 100000000,
		"-52.50": -5250, "-0.01": -1, "999999999999.99": 99999999999999,
	}
	for in, want := range ok {
		got, err := ParseSomoni(in)
		if err != nil || got.Dirams() != want {
			t.Errorf("ParseSomoni(%q) = %d, %v; ожидалось %d", in, got.Dirams(), err, want)
		}
	}
	for _, in := range []string{"", "abc", "52.505", "52.", ".5", "1e2", " 5", "+5", "1000000000000", "--1", "5.-1", "99999999999999999999"} {
		if _, err := ParseSomoni(in); !errors.Is(err, ErrInvalid) {
			t.Errorf("ParseSomoni(%q) должен вернуть ErrInvalid, получили %v", in, err)
		}
	}
}

func TestString(t *testing.T) {
	cases := map[int64]string{0: "0.00", 1: "0.01", 5250: "52.50", 100: "1.00", -5: "-0.05", -5250: "-52.50"}
	for d, want := range cases {
		if got := FromDirams(d).String(); got != want {
			t.Errorf("String(%d) = %s, ожидалось %s", d, got, want)
		}
	}
}

func TestScanValue(t *testing.T) {
	var s Somoni
	if err := s.Scan([]byte("52.50")); err != nil || s.Dirams() != 5250 {
		t.Fatalf("Scan []byte: %v %d", err, s.Dirams())
	}
	if err := s.Scan("0.01"); err != nil || s.Dirams() != 1 {
		t.Fatalf("Scan string: %v", err)
	}
	if err := s.Scan(int64(7)); err != nil || s.Dirams() != 700 {
		t.Fatalf("Scan int64: %v", err)
	}
	if err := s.Scan(float64(1.5)); err == nil {
		t.Fatal("float64 должен отвергаться")
	}
	v, _ := FromDirams(5250).Value()
	if v != "52.50" {
		t.Fatalf("Value = %v", v)
	}
}

func TestJSONRoundTrip(t *testing.T) {
	b, err := json.Marshal(FromDirams(5250))
	if err != nil || string(b) != "52.50" {
		t.Fatalf("Marshal = %s %v", b, err)
	}
	b, _ = json.Marshal(FromSomoni(900))
	if string(b) != "900.00" {
		t.Fatalf("Marshal целых = %s", b)
	}
	for in, want := range map[string]int64{"52.5": 5250, "52.50": 5250, "52": 5200, `"52.50"`: 5250, "-1.25": -125} {
		var s Somoni
		if err := json.Unmarshal([]byte(in), &s); err != nil || s.Dirams() != want {
			t.Errorf("Unmarshal %s = %d %v", in, s.Dirams(), err)
		}
	}
	for _, in := range []string{"52.505", `"abc"`, "true", "1e3", `"1000000000000"`} {
		var s Somoni
		if err := json.Unmarshal([]byte(in), &s); err == nil {
			t.Errorf("Unmarshal %s должен вернуть ошибку", in)
		}
	}
}

func TestPercentRounding(t *testing.T) {
	cases := []struct {
		base int64
		p    int64
		want int64
	}{
		{5250, 15, 788}, {3333, 15, 500}, {1, 50, 1}, {-5250, 15, -788}, {-1, 50, -1}, {1, 49, 0}, {10000, 10, 1000},
	}
	for _, c := range cases {
		if got := FromDirams(c.base).Percent(c.p).Dirams(); got != c.want {
			t.Errorf("%d дирам * %d%% = %d, ожидалось %d", c.base, c.p, got, c.want)
		}
	}
	if FromDirams(1).MulRatio(1, 2).Dirams() != 1 {
		t.Error("0.5 дирама должно округляться до 1")
	}
}

func TestArithmetic(t *testing.T) {
	a, b := FromDirams(150), FromDirams(50)
	if a.Add(b) != 200 || a.Sub(b) != 100 || a.Neg() != -150 || Min(a, b) != b || a.IsWholeSomoni() || !FromSomoni(5).IsWholeSomoni() {
		t.Fatal("арифметика")
	}
}
