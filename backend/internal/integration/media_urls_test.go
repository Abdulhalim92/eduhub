package integration_test

import (
	"context"
	"strings"
	"testing"

	"github.com/line/eduhub-backend/internal/auth"
	"github.com/line/eduhub-backend/internal/modules/marketplace"
)

// Ссылки на картинки (ADR 0019): у награды — imageUrl на файл центра, у курса — cover на файл обложки.
// Хранилище в тестах — StubStorage: ссылка вида stub://download/<ключ>.

func TestRewardImageURL_StudentAndCenter(t *testing.T) {
	e := newB9Env(t)
	ctx := context.Background()
	fid := seedUploadedFile(t, e.db, e.center, "rewards/medal.png", 1024)
	with := e.id(`INSERT INTO rewards (center_id, name, category, price, status, image_file_id) VALUES (?, 'Медаль', 'Мерч', 10, 'active', ?) RETURNING id`, e.center, fid)
	without := e.reward(10, nil)
	e.svc.SetFileLinker(newFiles(e.db))

	cat, err := e.svc.Catalog(ctx, auth.RoleParent, e.parent, 0, e.student)
	if err != nil {
		t.Fatal(err)
	}
	got := map[int64]*string{}
	for _, it := range cat.Items {
		got[it.ID] = it.ImageURL
	}
	if u := got[with]; u == nil || *u != "stub://download/rewards/medal.png" {
		t.Fatalf("imageUrl награды с картинкой: %v", u)
	}
	if u := got[without]; u != nil {
		t.Fatalf("imageUrl без картинки должен быть null: %v", *u)
	}

	cab := newCabinet(e.db)
	cab.SetFileLinker(newFiles(e.db))
	list, err := cab.RewardsList(ctx, e.center, "", nil, nil, 1, 50)
	if err != nil {
		t.Fatal(err)
	}
	found := false
	for _, it := range list.Items {
		if it.ID == with {
			found = true
			if it.ImageURL == nil || *it.ImageURL != "stub://download/rewards/medal.png" {
				t.Fatalf("imageUrl в кабинете: %v", it.ImageURL)
			}
		}
	}
	if !found {
		t.Fatal("награда не найдена в кабинете")
	}
}

func TestCourseCoverFromFile(t *testing.T) {
	db, _ := freshDB(t)
	seedProPlan(t, db)
	center := makeCenter(t, db, "pro", 0, 0, 0)
	m, _ := newMarketplace(db)
	m.SetFileLinker(newFiles(db))
	fid := seedUploadedFile(t, db, center, "covers/python.jpg", 2048)
	var withCover, plain int64
	mustScan := func(dst *int64, q string, a ...any) {
		t.Helper()
		if err := db.Raw(q, a...).Scan(dst).Error; err != nil {
			t.Fatal(err)
		}
	}
	mustScan(&withCover, `INSERT INTO courses (title, direction, status, owner_center_id, cover_file_id) VALUES ('Python', 'IT и программирование', 'private', ?, ?) RETURNING id`, center, fid)
	mustScan(&plain, `INSERT INTO courses (title, direction, status, owner_center_id) VALUES ('Английский', 'Языки', 'private', ?) RETURNING id`, center)
	caller := marketplace.Caller{CenterID: &center}

	page, err := m.GetCourse(context.Background(), withCover, caller)
	if err != nil {
		t.Fatal(err)
	}
	if page.Course.Cover != "stub://download/covers/python.jpg" {
		t.Fatalf("обложка из файла: %q", page.Course.Cover)
	}
	page, err = m.GetCourse(context.Background(), plain, caller)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(page.Course.Cover, "src/assets/courses/") {
		t.Fatalf("стандартная обложка: %q", page.Course.Cover)
	}
}
