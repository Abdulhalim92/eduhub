package files

import (
	"strings"
	"testing"
)

func TestSanitizeName(t *testing.T) {
	cases := []struct{ in, want string }{
		{"Решение.pdf", "Решение.pdf"},
		{"  фото 1.png  ", "фото 1.png"},
		{"../../etc/passwd", "passwd"},
		{`C:\Users\Ученик\эссе.docx`, "эссе.docx"},
		{"a\x00b\nc.pdf", "abc.pdf"},
		{"", ""},
		{"..", ""},
		{"/", ""},
		{strings.Repeat("я", 250) + ".pdf", strings.Repeat("я", 200)},
	}
	for _, c := range cases {
		if got := sanitizeName(c.in); got != c.want {
			t.Errorf("sanitizeName(%q) = %q, ждали %q", c.in, got, c.want)
		}
	}
}
