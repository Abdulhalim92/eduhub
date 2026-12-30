// Курсы маркетплейса с программой и покупками центров.

package main

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"github.com/line/eduhub-backend/internal/modules/marketplace"
	"gorm.io/gorm"
)

// courseDemo — данные демо-курса (как db.courses в api.js).
type courseDemo struct {
	id                     int64
	title, direction, note string
	lessons, tests         int
	status                 string
	price                  int64
	buyersOther            int
	description            string
}

func seedMarketplace(ctx context.Context, db *gorm.DB) error {
	var n int64
	if err := db.WithContext(ctx).Table("courses").Count(&n).Error; err != nil {
		return err
	}
	if n > 0 {
		slog.Info("marketplace seed skipped (courses exist)")
		return nil
	}
	demos := []courseDemo{
		{1, "Английский язык · Уровень B1", "Языки", "PDF-планы", 36, 12, "published", 1200, 15, "Курс общего английского уровня B1: грамматика, лексика по темам, аудирование и письмо."},
		{2, "Подготовка к НЦТ · Математика", "Подготовка к НЦТ", "Автопроверка", 48, 24, "published", 1500, 26, "Системная подготовка к национальному централизованному тестированию по математике."},
		{3, "Python для школьников · Старт", "IT и программирование", "Практикум", 24, 0, "draft", 950, 0, "Первое знакомство школьников с программированием на Python."},
		{4, "Таджикский язык · Базовый курс", "Языки", "Аудиоматериалы", 30, 10, "published", 800, 10, "Базовый курс таджикского языка для детей и взрослых."},
		{5, "Ментальная арифметика · Уровень 1", "Математика", "Карточки и игры", 20, 8, "published", 700, 6, "Ментальная арифметика, уровень 1: счёты, формулы, игры."},
		{6, "Scratch и основы алгоритмов", "IT и программирование", "Проекты", 18, 6, "draft", 600, 0, "Алгоритмическое мышление через визуальное программирование в Scratch."},
	}
	for _, d := range demos {
		content, seq := genContent(d.lessons, d.tests)
		c := marketplace.Course{
			ID: d.id, Title: d.title, Direction: d.direction, Description: d.description, Note: d.note,
			Status: d.status, PriceDiram: som(d.price), Lessons: d.lessons, Tests: d.tests, BuyersOther: d.buyersOther,
			Content: content, ContentSeq: seq,
		}
		if err := db.WithContext(ctx).Create(&c).Error; err != nil {
			return err
		}
	}
	if err := bumpSequence(ctx, db, "courses"); err != nil {
		return err
	}

	// Выданные доступы: [centerId, courseId, source, invoiceId, daysAgo].
	type accSeed struct {
		centerID, courseID int64
		source, invoiceID  string
		days               int
	}
	lessonsTests := map[int64][2]int{}
	for _, d := range demos {
		lessonsTests[d.id] = [2]int{d.lessons, d.tests}
	}
	accesses := []accSeed{
		{1, 1, "invoice", "INV-1030", 34}, {1, 2, "invoice", "INV-1031", 30}, {2, 2, "invoice", "INV-1032", 21},
		{4, 1, "bonus", "", 9}, {18, 4, "invoice", "INV-1038", 4}, {5, 5, "invoice", "INV-1035", 12},
	}
	for _, a := range accesses {
		vt := lessonsTests[a.courseID]
		acc := marketplace.Access{
			CenterID: a.centerID, CourseID: a.courseID, Source: a.source, GrantedAt: time.Now().UTC().AddDate(0, 0, -a.days),
			Status: "active", VersionLessons: vt[0], VersionTests: vt[1],
		}
		if a.invoiceID != "" {
			acc.InvoiceID = ptrStr(a.invoiceID)
		}
		if a.source == "bonus" {
			acc.Reason = "Бонус за долгое сотрудничество"
		}
		if err := db.WithContext(ctx).Create(&acc).Error; err != nil {
			return err
		}
	}

	// Заявки центров.
	reqs := []marketplace.Request{
		{ID: 1, CenterID: 2, CourseID: 4, Status: "new", Note: "Нужен для новой группы таджикского языка", CreatedAt: time.Now().UTC().AddDate(0, 0, -1)},
		{ID: 2, CenterID: 18, CourseID: 2, Status: "new", CreatedAt: time.Now().UTC().Add(-5 * time.Hour)},
		{ID: 3, CenterID: 5, CourseID: 1, Status: "rejected", Reason: "Центр уже получил курс другим способом", CreatedAt: time.Now().UTC().AddDate(0, 0, -6), DecidedAt: ptrTime(time.Now().UTC().AddDate(0, 0, -5))},
	}
	if err := db.WithContext(ctx).Create(&reqs).Error; err != nil {
		return err
	}
	if err := bumpSequence(ctx, db, "course_requests"); err != nil {
		return err
	}
	slog.Info("marketplace seed done", "courses", len(demos), "accesses", len(accesses), "requests", len(reqs))
	return nil
}

// genContent строит программу с ровно nLessons уроками и nTests тестами (по образцу genContent из api.js).
func genContent(nLessons, nTests int) (marketplace.Program, int64) {
	var seq int64 = 1
	next := func() int64 { id := seq; seq++; return id }
	modules := []marketplace.Module{}
	for i := 0; i < nLessons; i++ {
		m := i / 6
		if len(modules) == m {
			modules = append(modules, marketplace.Module{ID: next(), Title: fmt.Sprintf("Модуль %d", m+1), Lessons: []marketplace.Lesson{}})
		}
		lesson := marketplace.Lesson{ID: next(), Title: fmt.Sprintf("Урок %d.%d", m+1, i%6+1), Materials: []marketplace.Material{}}
		lesson.Materials = append(lesson.Materials, marketplace.Material{ID: next(), Type: "plan", Name: fmt.Sprintf("План урока %d.%d.pdf", m+1, i%6+1), Size: "1,2 МБ"})
		if i < nTests {
			lesson.Materials = append(lesson.Materials, marketplace.Material{ID: next(), Type: "test", Name: fmt.Sprintf("Тест %d", i+1), Size: "10 вопросов"})
		}
		modules[m].Lessons = append(modules[m].Lessons, lesson)
	}
	return marketplace.Program{Modules: modules}, seq
}
