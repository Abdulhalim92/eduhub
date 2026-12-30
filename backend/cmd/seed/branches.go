// Филиалы центров и заявки на модерацию.

package main

import (
	"context"
	"log/slog"
	"time"

	"github.com/line/eduhub-backend/internal/modules/branches"
	"github.com/line/eduhub-backend/internal/modules/moderation"
	"gorm.io/gorm"
)

func seedModeration(ctx context.Context, db *gorm.DB) error {
	var n int64
	if err := db.WithContext(ctx).Table("branch_submissions").Count(&n).Error; err != nil {
		return err
	}
	if n > 0 {
		slog.Info("moderation seed skipped (submissions exist)")
		return nil
	}
	subs := []moderation.Submission{
		{
			ID: 1, CenterID: 1, Branch: "Филиал «Сино»", City: "Душанбе", District: "Сино", Address: "ул. Рудаки, 98", Phone: "+992 90 100 10 01",
			GPSLat: 38.5601, GPSLng: 68.7794, GeoLat: 38.5603, GeoLng: 68.7791, Status: "pending", SubmittedBy: "Анна Смирнова", SubmittedAt: time.Now().UTC(),
			DescRU: "Центр «Перспектива» — подготовка к НЦТ, математика и английский для школьников 7–17 лет. Малые группы до 10 человек.",
			DescTJ: "Маркази «Перспектива» — омодагӣ ба НЦТ, математика ва забони англисӣ барои хонандагони 7–17 сола.",
		},
		{
			ID: 2, CenterID: 7, Branch: "Филиал «Фирдавси»", City: "Душанбе", District: "Фирдавси", Address: "пр. Айни, 24", Phone: "+992 90 100 10 07",
			GPSLat: 38.5530, GPSLng: 68.7960, GeoLat: 38.5568, GeoLng: 68.7955, Status: "pending", SubmittedBy: "Ситора Назарова", SubmittedAt: time.Now().UTC(),
			DescRU: "Sitora Kids — развивающие занятия для детей 4–10 лет: рисование, шахматы, подготовка к школе и английский в игровой форме.",
			DescTJ: "Sitora Kids — машғулотҳои рушддиҳанда барои кӯдакони 4–10 сола: наққошӣ, шоҳмот, омодагӣ ба мактаб.",
			DescEN: "Sitora Kids offers developmental classes for children aged 4–10.",
		},
		{
			ID: 3, CenterID: 4, Branch: "Филиал «Панчшанбе»", City: "Худжанд", District: "Панчшанбе", Address: "ул. Мавлонбекова, 15", Phone: "+992 92 200 20 04",
			GPSLat: 40.2826, GPSLng: 69.6220, GeoLat: 40.2828, GeoLng: 69.6224, Status: "pending", SubmittedBy: "Шахноза Юсупова", SubmittedAt: time.Now().UTC(),
			DescRU: "Дониш — программирование и робототехника для подростков. Собственная лаборатория, проектная работа, участие в олимпиадах.",
			DescEN: "Donish teaches programming and robotics to teenagers.",
		},
		{
			ID: 4, CenterID: 8, Branch: "Филиал «Пахтакор»", City: "Худжанд", District: "Пахтакор", Address: "ул. Исмоили Сомони, 7", Phone: "+992 92 200 20 08",
			GPSLat: 40.2790, GPSLng: 69.6180, GeoLat: 40.2791, GeoLng: 69.6183, Status: "pending", SubmittedBy: "Зебо Каримова", SubmittedAt: time.Now().UTC(),
			DescRU: "Zebo Lingua — языковая студия: английский, русский, турецкий. Группы по уровням, разговорные клубы, подготовка к IELTS.",
			DescTJ: "Zebo Lingua — студияи забонҳо: англисӣ, русӣ, туркӣ. Гурӯҳҳо аз рӯи сатҳ, клубҳои гуфтугӯӣ.",
			DescEN: "Zebo Lingua is a language studio: English, Russian, Turkish.",
		},
	}
	// Филиал создаётся при подаче заявки, как в moderation.Service: первый филиал центра становится главным.
	if err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
		for i := range subs {
			id, err := branches.EnsureID(ctx, tx, subs[i].CenterID, subs[i].Branch)
			if err != nil {
				return err
			}
			subs[i].BranchID = id
		}
		return tx.Create(&subs).Error
	}); err != nil {
		return err
	}
	if err := bumpSequence(ctx, db, "branch_submissions"); err != nil {
		return err
	}
	// branches_used центра должен совпадать с числом его филиалов (branch_submissions),
	// иначе показатель расходится с /centers/{id}/branches.
	if err := db.WithContext(ctx).Exec(
		`UPDATE centers c SET branches_used = (SELECT count(*) FROM branch_submissions b WHERE b.center_id = c.id)`).Error; err != nil {
		return err
	}
	slog.Info("moderation seed done", "submissions", len(subs))
	return nil
}
