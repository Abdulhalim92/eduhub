// Package money хранит и считает деньги в сомони с точностью до дирама (1 сомони = 100 дирам).
// Внутри — целое число дирам (int64), в БД NUMERIC(14,2) в сомони, в JSON — число сомони
// с двумя знаками (52.50). Никогда float; одна валюта — сомони. См. .claude/rules/money.md.
package money

import (
	"database/sql/driver"
	"encoding/json"
	"errors"
	"fmt"
	"reflect"
	"strconv"
	"strings"
)

// DiramPerSomoni — число дирам в одном сомони.
const DiramPerSomoni = 100

// maxDirams — предел NUMERIC(14,2): 12 цифр до запятой и 2 после.
const maxDirams = 1_000_000_000_000 * DiramPerSomoni

// ErrInvalid — сумма не разобрана: не число, больше двух знаков или вне диапазона NUMERIC(14,2).
var ErrInvalid = errors.New("money: некорректная сумма")

// Somoni — денежная сумма в сомони с точностью до дирама; хранится целым числом дирам.
type Somoni int64

// FromDirams создаёт сумму из целого числа дирам.
func FromDirams(d int64) Somoni { return Somoni(d) }

// FromSomoni создаёт сумму из целых сомони.
func FromSomoni(s int64) Somoni { return Somoni(s * DiramPerSomoni) }

// ParseSomoni разбирает "52", "52.5", "52.50", "-0.01" как текст (без float).
// Больше двух знаков, пустая строка, экспонента, пробелы и выход за NUMERIC(14,2) — ErrInvalid.
func ParseSomoni(s string) (Somoni, error) {
	if s == "" {
		return 0, fmt.Errorf("%w: пустая строка", ErrInvalid)
	}
	neg := false
	body := s
	if body[0] == '-' {
		neg = true
		body = body[1:]
	}
	whole, frac, hasDot := strings.Cut(body, ".")
	if !allDigits(whole) || (hasDot && (len(frac) > 2 || !allDigits(frac))) {
		return 0, fmt.Errorf("%w: %q", ErrInvalid, s)
	}
	if len(whole) > 12 {
		return 0, fmt.Errorf("%w: %q вне диапазона", ErrInvalid, s)
	}
	w, err := strconv.ParseInt(whole, 10, 64)
	if err != nil {
		return 0, fmt.Errorf("%w: %q: %v", ErrInvalid, s, err)
	}
	for len(frac) < 2 {
		frac += "0"
	}
	f, _ := strconv.ParseInt(frac, 10, 64)
	total := w*DiramPerSomoni + f
	if total >= maxDirams {
		return 0, fmt.Errorf("%w: %q вне диапазона", ErrInvalid, s)
	}
	if neg {
		total = -total
	}
	return Somoni(total), nil
}

func allDigits(s string) bool {
	if s == "" {
		return false
	}
	for i := 0; i < len(s); i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return true
}

// Dirams возвращает сумму в дирамах.
func (s Somoni) Dirams() int64 { return int64(s) }

// IsWholeSomoni сообщает, что сумма кратна сомони (нет дирам).
func (s Somoni) IsWholeSomoni() bool { return int64(s)%DiramPerSomoni == 0 }

// Add, Sub, Neg — точная арифметика в дирамах.
func (s Somoni) Add(o Somoni) Somoni { return s + o }
func (s Somoni) Sub(o Somoni) Somoni { return s - o }
func (s Somoni) Neg() Somoni         { return -s }

// Min возвращает меньшую из двух сумм.
func Min(a, b Somoni) Somoni {
	if a < b {
		return a
	}
	return b
}

// MulRatio возвращает s*num/den с округлением до дирама: половина — от нуля
// (0,005 → 0,01; для отрицательных симметрично: -0,005 → -0,01). den должен быть > 0.
func (s Somoni) MulRatio(num, den int64) Somoni {
	if den <= 0 {
		return 0
	}
	n := int64(s) * num
	q, r := n/den, n%den
	if r < 0 {
		r = -r
	}
	if 2*r >= den {
		if n < 0 {
			q--
		} else {
			q++
		}
	}
	return Somoni(q)
}

// Percent возвращает p процентов от суммы; правила округления — как у MulRatio.
func (s Somoni) Percent(p int64) Somoni { return s.MulRatio(p, 100) }

// String печатает сомони с двумя знаками: "52.50".
func (s Somoni) String() string {
	v := int64(s)
	sign := ""
	if v < 0 {
		sign = "-"
		v = -v
	}
	return fmt.Sprintf("%s%d.%02d", sign, v/DiramPerSomoni, v%DiramPerSomoni)
}

// Value реализует driver.Valuer: NUMERIC(14,2) передаётся строкой "52.50".
func (s Somoni) Value() (driver.Value, error) { return s.String(), nil }

// Scan реализует sql.Scanner: NUMERIC приходит как []byte/string; целое int64 трактуется как целые сомони;
// float64 отвергается (потеря точности).
func (s *Somoni) Scan(src any) error {
	switch v := src.(type) {
	case nil:
		*s = 0
		return nil
	case []byte:
		return s.set(string(v))
	case string:
		return s.set(v)
	case int64:
		*s = FromSomoni(v)
		return nil
	default:
		return fmt.Errorf("%w: неподдерживаемый тип %T", ErrInvalid, src)
	}
}

func (s *Somoni) set(str string) error {
	p, err := ParseSomoni(strings.TrimSpace(str))
	if err != nil {
		return err
	}
	*s = p
	return nil
}

// MarshalJSON сериализует в число сомони с двумя знаками: 52.00, 52.50.
func (s Somoni) MarshalJSON() ([]byte, error) { return []byte(s.String()), nil }

// UnmarshalJSON принимает число (52, 52.5, 52.50) или строку ("52.50"); null оставляет значение.
func (s *Somoni) UnmarshalJSON(b []byte) error {
	str := string(b)
	if str == "null" {
		return nil
	}
	raw := str
	if len(str) >= 2 && str[0] == '"' && str[len(str)-1] == '"' {
		str = str[1 : len(str)-1]
	}
	if err := s.set(str); err != nil {
		// *json.UnmarshalTypeError: декодер дописывает в Field путь к полю (например "amount"),
		// поэтому транспорт отвечает 400 VALIDATION с fields.<поле>, а не общим текстом.
		if len(raw) > 32 {
			raw = raw[:32] + "…"
		}
		return &json.UnmarshalTypeError{Value: "сумма " + raw, Type: reflect.TypeFor[Somoni]()}
	}
	return nil
}
