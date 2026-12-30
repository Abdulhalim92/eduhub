package pdfdoc

import (
	"bytes"
	"os"
	"strings"
	"testing"
)

func TestRender(t *testing.T) {
	long := strings.Repeat("Ученик обязуется посещать занятия по расписанию группы. ", 120)
	b, err := Render(Doc{
		Title: "Квитанция об оплате № R-1", Subtitle: "30.12.2026", Issuer: "Учебный центр «Ҳунар»",
		Fields:     []Field{{"Ученик", "Фаридун Қодиров"}, {"Сумма", "450.00 сомони"}},
		Table:      &Table{Headers: []string{"Дата", "Сумма"}, Rows: [][]string{{"01.12.2026", "100.00"}}, Total: []string{"Итого", "100.00"}},
		Paragraphs: []string{long}, Signatures: []string{"Кассир"},
	})
	if err != nil {
		t.Fatal(err)
	}
	// PDFDOC_OUT=путь — сохранить образец для просмотра глазами.
	if out := os.Getenv("PDFDOC_OUT"); out != "" {
		if err := os.WriteFile(out, b, 0o600); err != nil {
			t.Fatal(err)
		}
	}
	if !bytes.HasPrefix(b, []byte("%PDF-")) {
		t.Fatal("не PDF")
	}
	if n := bytes.Count(b, []byte("/Type /Page\n")) + bytes.Count(b, []byte("/Type /Page ")); n < 2 {
		t.Logf("страниц по маркеру: %d", n)
	}
}
