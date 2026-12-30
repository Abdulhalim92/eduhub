// Package pdfdoc строит нефискальные PDF-документы платформы (квитанция, счёт и акт, справка о выплатах,
// договор): заголовок, реквизиты «поле — значение», таблица, абзацы текста. Каждая страница помечена
// «Не фискальный документ» (BR-061). Шрифт — встроенный Noto Sans (assets).
package pdfdoc

import (
	"bytes"
	"fmt"
	"strings"

	"github.com/line/eduhub-backend/assets"
	"github.com/signintech/gopdf"
)

// NonFiscalMark — обязательная пометка каждой страницы документа.
const NonFiscalMark = "Не фискальный документ"

// Field — строка реквизитов «поле — значение».
type Field struct {
	Label string
	Value string
}

// Table — таблица документа; Widths — доли ширины колонок (сумма 1), пусто — поровну.
type Table struct {
	Headers []string
	Rows    [][]string
	Widths  []float64
	Total   []string // итоговая строка (жирным); пусто — без итога
}

// Doc — содержимое документа.
type Doc struct {
	Title      string
	Subtitle   string // номер и дата документа
	Issuer     string // кто выдал (центр или платформа)
	Fields     []Field
	Table      *Table
	Paragraphs []string
	Signatures []string // подписи сторон внизу документа
}

const (
	family   = "noto"
	margin   = 50.0
	bodySize = 11.0
	lineH    = 16.0
)

type writer struct {
	pdf   *gopdf.GoPdf
	y     float64
	width float64
	page  float64
}

// Render строит PDF и возвращает его байты.
func Render(d Doc) ([]byte, error) {
	pdf := &gopdf.GoPdf{}
	pdf.Start(gopdf.Config{PageSize: *gopdf.PageSizeA4})
	pdf.SetInfo(gopdf.PdfInfo{Title: d.Title, Creator: "Линия"})
	if err := pdf.AddTTFFontData(family, assets.NotoSansRegular); err != nil {
		return nil, fmt.Errorf("pdfdoc: font: %w", err)
	}
	if err := pdf.AddTTFFontDataWithOption(family, assets.NotoSansBold, gopdf.TtfOption{Style: gopdf.Bold}); err != nil {
		return nil, fmt.Errorf("pdfdoc: bold font: %w", err)
	}
	w := &writer{pdf: pdf, width: gopdf.PageSizeA4.W - 2*margin, page: gopdf.PageSizeA4.H}
	if err := w.newPage(); err != nil {
		return nil, err
	}
	if err := w.content(d); err != nil {
		return nil, err
	}
	var buf bytes.Buffer
	if _, err := pdf.WriteTo(&buf); err != nil {
		return nil, fmt.Errorf("pdfdoc: write: %w", err)
	}
	return buf.Bytes(), nil
}

func (w *writer) content(d Doc) error {
	if d.Issuer != "" {
		if err := w.text(d.Issuer, "", bodySize, 0); err != nil {
			return err
		}
		w.y += 6
	}
	if err := w.text(d.Title, "B", 16, 0); err != nil {
		return err
	}
	if d.Subtitle != "" {
		if err := w.text(d.Subtitle, "", bodySize, 0); err != nil {
			return err
		}
	}
	w.y += 10
	for _, f := range d.Fields {
		if err := w.field(f); err != nil {
			return err
		}
	}
	if d.Table != nil {
		w.y += 8
		if err := w.table(*d.Table); err != nil {
			return err
		}
	}
	for _, p := range d.Paragraphs {
		w.y += 6
		if err := w.text(p, "", bodySize, 0); err != nil {
			return err
		}
	}
	if len(d.Signatures) > 0 {
		w.y += 30
		for _, s := range d.Signatures {
			if err := w.text(s+": ____________________", "", bodySize, 0); err != nil {
				return err
			}
			w.y += 10
		}
	}
	return nil
}

// newPage открывает страницу и печатает пометку «Не фискальный документ» сверху и снизу.
func (w *writer) newPage() error {
	w.pdf.AddPage()
	if err := w.pdf.SetFont(family, "B", 9); err != nil {
		return fmt.Errorf("pdfdoc: font: %w", err)
	}
	w.pdf.SetTextColor(150, 40, 40)
	for _, y := range []float64{24, w.page - 30} {
		w.pdf.SetXY(margin, y)
		if err := w.pdf.CellWithOption(&gopdf.Rect{W: w.width, H: 12}, NonFiscalMark, gopdf.CellOption{Align: gopdf.Right}); err != nil {
			return fmt.Errorf("pdfdoc: mark: %w", err)
		}
	}
	w.pdf.SetTextColor(0, 0, 0)
	w.y = 56
	return nil
}

func (w *writer) ensure(h float64) error {
	if w.y+h <= w.page-50 {
		return nil
	}
	return w.newPage()
}

// text печатает абзац с переносом по ширине; indent — отступ слева.
func (w *writer) text(s, style string, size, indent float64) error {
	if err := w.pdf.SetFont(family, style, size); err != nil {
		return fmt.Errorf("pdfdoc: font: %w", err)
	}
	h := size + 5
	for _, para := range strings.Split(s, "\n") {
		lines, err := w.split(para, w.width-indent)
		if err != nil {
			return err
		}
		for _, ln := range lines {
			if err := w.ensure(h); err != nil {
				return err
			}
			if err := w.pdf.SetFont(family, style, size); err != nil {
				return fmt.Errorf("pdfdoc: font: %w", err)
			}
			w.pdf.SetXY(margin+indent, w.y)
			if err := w.pdf.Cell(nil, ln); err != nil {
				return fmt.Errorf("pdfdoc: text: %w", err)
			}
			w.y += h
		}
	}
	return nil
}

func (w *writer) split(s string, width float64) ([]string, error) {
	if strings.TrimSpace(s) == "" {
		return []string{""}, nil
	}
	lines, err := w.pdf.SplitTextWithWordWrap(s, width)
	if err != nil {
		return nil, fmt.Errorf("pdfdoc: wrap: %w", err)
	}
	return lines, nil
}

func (w *writer) field(f Field) error {
	labelW := w.width * 0.35
	if err := w.pdf.SetFont(family, "", bodySize); err != nil {
		return fmt.Errorf("pdfdoc: font: %w", err)
	}
	lines, err := w.split(f.Value, w.width-labelW)
	if err != nil {
		return err
	}
	if err := w.ensure(lineH * float64(len(lines))); err != nil {
		return err
	}
	w.pdf.SetTextColor(90, 90, 90)
	w.pdf.SetXY(margin, w.y)
	if err := w.pdf.Cell(&gopdf.Rect{W: labelW, H: lineH}, f.Label); err != nil {
		return fmt.Errorf("pdfdoc: field: %w", err)
	}
	w.pdf.SetTextColor(0, 0, 0)
	for _, ln := range lines {
		w.pdf.SetXY(margin+labelW, w.y)
		if err := w.pdf.Cell(nil, ln); err != nil {
			return fmt.Errorf("pdfdoc: field: %w", err)
		}
		w.y += lineH
	}
	return nil
}

func (w *writer) table(t Table) error {
	n := len(t.Headers)
	widths := t.Widths
	if len(widths) != n {
		widths = make([]float64, n)
		for i := range widths {
			widths[i] = 1 / float64(n)
		}
	}
	row := func(cells []string, style string) error {
		if err := w.ensure(lineH + 4); err != nil {
			return err
		}
		if err := w.pdf.SetFont(family, style, 10); err != nil {
			return fmt.Errorf("pdfdoc: font: %w", err)
		}
		x := margin
		for i := 0; i < n; i++ {
			cw := widths[i] * w.width
			val := ""
			if i < len(cells) {
				val = cells[i]
			}
			w.pdf.SetXY(x, w.y)
			if err := w.pdf.CellWithOption(&gopdf.Rect{W: cw, H: lineH + 4}, " "+fit(w.pdf, val, cw-6),
				gopdf.CellOption{Border: gopdf.AllBorders, Align: gopdf.Left | gopdf.Middle}); err != nil {
				return fmt.Errorf("pdfdoc: cell: %w", err)
			}
			x += cw
		}
		w.y += lineH + 4
		return nil
	}
	if err := row(t.Headers, "B"); err != nil {
		return err
	}
	for _, r := range t.Rows {
		if err := row(r, ""); err != nil {
			return err
		}
	}
	if len(t.Total) > 0 {
		return row(t.Total, "B")
	}
	return nil
}

// fit обрезает текст ячейки по ширине с многоточием.
func fit(pdf *gopdf.GoPdf, s string, width float64) string {
	if wd, err := pdf.MeasureTextWidth(s); err == nil && wd <= width {
		return s
	}
	r := []rune(s)
	for len(r) > 0 {
		r = r[:len(r)-1]
		if wd, err := pdf.MeasureTextWidth(string(r) + "…"); err == nil && wd <= width {
			return string(r) + "…"
		}
	}
	return ""
}
