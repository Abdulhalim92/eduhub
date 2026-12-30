// Package assets встраивает в бинарник статические ресурсы бэкенда.
package assets

import _ "embed"

// Шрифт Noto Sans (SIL Open Font License 1.1, fonts/OFL.txt): кириллица, включая таджикские буквы.
// Используется для нефискальных PDF-документов (internal/pdfdoc).
var (
	//go:embed fonts/NotoSans-Regular.ttf
	NotoSansRegular []byte
	//go:embed fonts/NotoSans-Bold.ttf
	NotoSansBold []byte
)
