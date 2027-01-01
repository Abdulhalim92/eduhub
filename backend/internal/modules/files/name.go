package files

import (
	"path"
	"strings"
	"unicode"
)

// maxNameRunes — предел длины имени файла.
const maxNameRunes = 200

// sanitizeName готовит имя файла к хранению и показу: только последняя часть пути (клиент может прислать
// «C:\папка\файл.pdf» или «../файл.pdf»), без управляющих символов, без пробелов по краям, до 200 знаков.
// Имя — только подпись: ключ в хранилище сервер генерирует сам, поэтому имя не влияет на путь файла.
func sanitizeName(raw string) string {
	name := strings.ReplaceAll(raw, `\`, "/")
	name = path.Base(name)
	if name == "." || name == "/" || name == ".." {
		return ""
	}
	name = strings.Map(func(r rune) rune {
		if unicode.IsControl(r) || r == unicode.ReplacementChar {
			return -1
		}
		return r
	}, name)
	name = strings.TrimSpace(name)
	if r := []rune(name); len(r) > maxNameRunes {
		name = strings.TrimSpace(string(r[:maxNameRunes]))
	}
	return name
}
