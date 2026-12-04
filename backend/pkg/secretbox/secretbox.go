// Package secretbox шифрует секреты «как есть» симметричным ключом (AES-256-GCM). Используется для
// хранения ключей подписи эквайринга в БД (NFR-SEC-040). Ключ — 32 байта; nonce кладётся в префикс
// шифртекста. Полная envelope-encryption с версией и ротацией — отдельный шаг (ADR 0016).
package secretbox

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"errors"
	"fmt"
	"io"
)

// Seal шифрует plaintext и возвращает nonce||ciphertext.
func Seal(key, plaintext []byte) ([]byte, error) {
	gcm, err := newGCM(key)
	if err != nil {
		return nil, err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return nil, fmt.Errorf("secretbox: nonce: %w", err)
	}
	return gcm.Seal(nonce, nonce, plaintext, nil), nil
}

// Open расшифровывает nonce||ciphertext.
func Open(key, box []byte) ([]byte, error) {
	gcm, err := newGCM(key)
	if err != nil {
		return nil, err
	}
	ns := gcm.NonceSize()
	if len(box) < ns {
		return nil, errors.New("secretbox: шифртекст слишком короткий")
	}
	plaintext, err := gcm.Open(nil, box[:ns], box[ns:], nil)
	if err != nil {
		return nil, fmt.Errorf("secretbox: open: %w", err)
	}
	return plaintext, nil
}

func newGCM(key []byte) (cipher.AEAD, error) {
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, fmt.Errorf("secretbox: key: %w", err)
	}
	return cipher.NewGCM(block)
}
