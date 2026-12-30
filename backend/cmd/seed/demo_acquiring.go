package main

import "github.com/line/eduhub-backend/pkg/secretbox"

// demo_acquiring — подключение эквайринга демо-центра для проверки онлайн-оплаты вручную (CTR-FIN-060).
// Только вне продакшена (seedDemo пропускается в production): секрет подписи демо-вебхуков известен и
// описан в README, шифруется ключом сервера (NFR-SEC-040) так же, как настоящий.
const (
	demoAcquiringToken  = "demo-acquiring-center1"
	demoAcquiringSecret = "demo-webhook-secret-dev-only"
	demoAcquiringURL    = "https://pay.example/checkout"
)

func (e *demoEnv) buildAcquiring(key []byte) {
	if e.err != nil || len(key) != 32 {
		return
	}
	if e.id(`SELECT count(*) FROM acquiring_connections WHERE conn_token = ?`, demoAcquiringToken) > 0 {
		return
	}
	enc, err := secretbox.Seal(key, []byte(demoAcquiringSecret))
	if err != nil {
		e.err = err
		return
	}
	e.exec(`INSERT INTO acquiring_connections (center_id, conn_token, secret_enc, provider, active, payment_url, webhook_format)
		VALUES (?, ?, ?, 'generic', true, ?, '{}')`, demoCenterID, demoAcquiringToken, enc, demoAcquiringURL)
}

// buildPayoutMethod — способ получения зарплаты демо-преподавателя: кошелёк, реквизиты зашифрованы ключом
// сервера, снаружи — маска (CTR-PAY-040, BR-054). Идемпотентно.
func (e *demoEnv) buildPayoutMethod(key []byte) {
	if e.err != nil || len(key) != 32 || e.teacherID == 0 {
		return
	}
	if e.id(`SELECT count(*) FROM staff_payout_methods WHERE center_id = ? AND staff_id = ?`, demoCenterID, e.teacherID) > 0 {
		return
	}
	const wallet = "+992 90 555 01 01"
	enc, err := secretbox.Seal(key, []byte(wallet))
	if err != nil {
		e.err = err
		return
	}
	e.exec(`INSERT INTO staff_payout_methods (center_id, staff_id, method, requisites_enc, requisites_mask) VALUES (?, ?, 'wallet', ?, '0101')`,
		demoCenterID, e.teacherID, enc)
}
