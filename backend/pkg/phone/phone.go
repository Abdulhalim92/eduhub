// Package phone нормализует телефонные номера Таджикистана.
package phone

import "strings"

const (
	countryCode = "992"
	subscriber  = 9
)

// ParseTJ разбирает номер Таджикистана: допускает пробелы, скобки, дефисы и префикс +992/992 либо его отсутствие.
// Возвращает отображаемый вид «+992 XX XXX XX XX» и E.164 «+992XXXXXXXXX».
func ParseTJ(raw string) (display, e164 string, ok bool) {
	s := strings.TrimSpace(raw)
	plus := strings.HasPrefix(s, "+")
	s = strings.TrimPrefix(s, "+")
	var b strings.Builder
	for _, r := range s {
		switch {
		case r >= '0' && r <= '9':
			b.WriteRune(r)
		case r == ' ' || r == '-' || r == '(' || r == ')':
		default:
			return "", "", false
		}
	}
	digits := b.String()
	switch {
	case len(digits) == subscriber && !plus:
	case len(digits) == len(countryCode)+subscriber && strings.HasPrefix(digits, countryCode):
		digits = digits[len(countryCode):]
	default:
		return "", "", false
	}
	display = "+992 " + digits[0:2] + " " + digits[2:5] + " " + digits[5:7] + " " + digits[7:9]
	return display, "+992" + digits, true
}
