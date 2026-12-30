package acquiring

import (
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
)

// Provider абстрагирует платёжный шлюз эквайринга. Реальный провайдер подключается после выбора (Q-006).
type Provider interface {
	// Verify проверяет подпись sig тела body секретом подключения.
	Verify(secret, body []byte, sig string) bool
}

// StubProvider — заглушка: подпись HMAC-SHA256(secret, body) в hex. Сравнение в постоянное время.
type StubProvider struct{}

// Verify реализует Provider.
func (StubProvider) Verify(secret, body []byte, sig string) bool {
	want, err := hex.DecodeString(sig)
	if err != nil {
		return false
	}
	m := hmac.New(sha256.New, secret)
	m.Write(body)
	return hmac.Equal(want, m.Sum(nil))
}
