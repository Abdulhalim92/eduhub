// Тарифы, менеджеры платформы и реестр демо-центров.

package main

import (
	"context"
	"time"

	"github.com/line/eduhub-backend/internal/modules/centers"
	"github.com/line/eduhub-backend/internal/modules/plans"
	"gorm.io/gorm"
	"gorm.io/gorm/clause"
)

func seedPlans(ctx context.Context, db *gorm.DB) error {
	rows := []plans.Plan{
		{ID: "start", Name: "Старт", PriceDiram: som(0), LimitStaff: 5, LimitStorageGB: 2, LimitBranches: 2, Active: true},
		{ID: "basic", Name: "Базовый", PriceDiram: som(400), LimitStaff: 10, LimitStorageGB: 10, LimitBranches: 3, ModulePayroll: true, Active: true},
		{ID: "pro", Name: "Про", PriceDiram: som(900), LimitStaff: 50, LimitStorageGB: 50, LimitBranches: 10, ModulePayroll: true, ModuleInventory: true, Active: true},
		{ID: "business", Name: "Бизнес", PriceDiram: som(1800), LimitStaff: 100, LimitStorageGB: 200, LimitBranches: 25, ModulePayroll: true, ModuleInventory: true, ModuleCRM: true, Active: true},
	}
	return db.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(&rows).Error
}

func seedManagers(ctx context.Context, db *gorm.DB) (map[string]int64, error) {
	names := []string{"Нигора Р.", "Фарход С.", "Мадина Т."}
	for _, n := range names {
		m := centers.Manager{Name: n, Active: true}
		if err := db.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(&m).Error; err != nil {
			return nil, err
		}
	}
	if err := bumpSequence(ctx, db, "managers"); err != nil {
		return nil, err
	}
	var all []centers.Manager
	if err := db.WithContext(ctx).Find(&all).Error; err != nil {
		return nil, err
	}
	ids := map[string]int64{}
	for _, m := range all {
		ids[m.Name] = m.ID
	}
	return ids, nil
}

// centerSeed повторяет данные центров из api.js (id, тариф, нагрузка, финансы).
type centerSeed struct {
	id                             int64
	name, city, owner, phone, plan string
	staff, storage, branches       int
	loginDays, lessons7d           int
	status                         string
	expiresIn                      *int // дней до конца подписки; nil — не истекает
	balance, overdraft             int64
	manager                        string
}

func seedCenters(ctx context.Context, db *gorm.DB, managerIDs map[string]int64) error {
	planID := map[string]string{"Старт": "start", "Базовый": "basic", "Про": "pro", "Бизнес": "business"}
	now := time.Now().UTC()
	for _, s := range centerData() {
		var lastLogin *time.Time
		t := now.AddDate(0, 0, -s.loginDays)
		lastLogin = &t
		var expires *time.Time
		if s.expiresIn != nil {
			e := now.AddDate(0, 0, *s.expiresIn)
			expires = &e
		}
		var managerID *int64
		if s.manager != "" {
			if id, ok := managerIDs[s.manager]; ok {
				managerID = &id
			}
		}
		c := centers.Center{
			ID:                  s.id,
			Name:                s.name,
			City:                s.city,
			Owner:               s.owner,
			Phone:               s.phone,
			PlanID:              planID[s.plan],
			BalanceDiram:        som(s.balance),
			OverdraftLimitDiram: 0, // овердрафт отключён в первой версии (спека 2.9, BR-005)
			StaffUsed:           s.staff,
			StorageUsedGB:       s.storage,
			BranchesUsed:        s.branches,
			LastLoginAt:         lastLogin,
			Lessons7d:           s.lessons7d,
			Status:              s.status,
			ExpiresAt:           expires,
			ManagerID:           managerID,
		}
		if err := db.WithContext(ctx).Clauses(clause.OnConflict{DoNothing: true}).Create(&c).Error; err != nil {
			return err
		}
	}
	return bumpSequence(ctx, db, "centers")
}

func centerData() []centerSeed {
	return []centerSeed{
		{1, "Центр Перспектива", "Душанбе", "Анна Смирнова", "+992 90 100 10 01", "Бизнес", 14, 45, 4, 0, 84, "active", ptrInt(41), 2400, 2000, ""},
		{2, "Indigo Academy", "Душанбе", "Рустам Хакимов", "+992 90 100 10 02", "Бизнес", 17, 40, 6, 0, 120, "active", ptrInt(6), 850, 2000, ""},
		{3, "Alpha School", "Душанбе", "Дилшод Азизов", "+992 90 100 10 03", "Про", 28, 20, 3, 11, 0, "active", ptrInt(52), 120, 800, "Нигора Р."},
		{4, "Дониш", "Худжанд", "Шахноза Юсупова", "+992 92 200 20 04", "Про", 22, 44, 4, 0, 66, "active", ptrInt(3), 310, 800, ""},
		{5, "Умед Плюс", "Душанбе", "Фарида Рахимова", "+992 90 100 10 05", "Базовый", 9, 7, 2, 13, 3, "active", ptrInt(9), -150, 300, ""},
		{6, "Рушд", "Бохтар", "Мансур Шарипов", "+992 93 300 30 06", "Базовый", 3, 2, 1, 16, 0, "active", ptrInt(12), 0, 300, ""},
		{7, "Sitora Kids", "Душанбе", "Ситора Назарова", "+992 90 100 10 07", "Про", 19, 12, 9, 1, 41, "active", ptrInt(5), 1200, 800, ""},
		{8, "Zebo Lingua", "Худжанд", "Зебо Каримова", "+992 92 200 20 08", "Базовый", 7, 9, 3, 0, 30, "active", ptrInt(2), 45, 300, ""},
		{9, "Math Lab", "Душанбе", "Парвиз Исмоилов", "+992 90 100 10 09", "Старт", 4, 1, 2, 2, 12, "active", nil, 0, 0, ""},
		{10, "English Hub", "Куляб", "Нодира Ахмедова", "+992 98 400 40 10", "Про", 12, 8, 2, 12, 2, "active", ptrInt(20), -420, 500, ""},
		{11, "Бахор", "Турсунзода", "Гулнора Саидова", "+992 90 100 10 11", "Базовый", 6, 4, 1, 0, 27, "active", ptrInt(-2), 30, 300, ""},
		{12, "Navigator", "Душанбе", "Бахтиёр Умаров", "+992 90 100 10 12", "Про", 31, 30, 5, 0, 98, "active", ptrInt(60), 3900, 800, ""},
		{13, "Огни знаний", "Худжанд", "Ойниса Мирзоева", "+992 92 200 20 13", "Бизнес", 16, 40, 8, 1, 74, "active", ptrInt(85), 1500, 2000, ""},
		{14, "Pamir Coding", "Хорог", "Алишер Назаров", "+992 93 300 30 14", "Базовый", 6, 3, 1, 15, 1, "active", ptrInt(27), -80, 300, ""},
		{15, "Kids Planet", "Душанбе", "Мехрангез Олимова", "+992 90 100 10 15", "Базовый", 8, 5, 2, 0, 44, "active", ptrInt(120), 600, 300, ""},
		{16, "Лидер", "Исфара", "Карим Тураев", "+992 92 200 20 16", "Базовый", 5, 6, 2, 5, 9, "active", ptrInt(45), 90, 300, ""},
		{17, "Школа будущего", "Душанбе", "Саидаъзам Р.", "+992 90 100 10 17", "Базовый", 0, 0, 1, 40, 0, "blocked", ptrInt(-30), -250, 300, ""},
		{18, "Дониёр Лингва", "Худжанд", "Дониёр Рахмонов", "+992 92 200 20 18", "Старт", 2, 1, 1, 0, 22, "active", nil, 3500, 0, ""},
		{19, "Тарона Скилс", "Душанбе", "Тарона Бобоева", "+992 90 100 10 19", "Старт", 3, 1, 1, 1, 31, "active", nil, 1000, 0, ""},
		{20, "Нур Академия", "Бохтар", "Нурулло Кароматов", "+992 93 300 30 20", "Старт", 1, 1, 1, 0, 12, "active", nil, 5000, 0, ""},
		{21, "Эврика", "Душанбе", "Эмина Саидова", "+992 90 100 10 21", "Базовый", 4, 1, 2, 0, 48, "active", ptrInt(70), 4200, 300, ""},
		{22, "Сармад", "Худжанд", "Сарвар Мирзоев", "+992 92 200 20 22", "Базовый", 6, 6, 2, 2, 57, "active", ptrInt(65), 2600, 300, ""},
		{23, "Фаро", "Куляб", "Фарход Давлатов", "+992 98 400 40 23", "Базовый", 3, 2, 1, 1, 25, "active", ptrInt(55), 800, 300, ""},
		{24, "Паёмбар IT", "Душанбе", "Пайомбар Одинаев", "+992 90 100 10 24", "Про", 6, 4, 2, 0, 64, "active", ptrInt(90), 6000, 800, ""},
		{25, "Дидор", "Исфара", "Дилором Шарипова", "+992 92 200 20 25", "Про", 4, 1, 1, 3, 36, "active", ptrInt(80), 3000, 800, ""},
		{26, "Лидерс Хаб", "Душанбе", "Леонид Исмоилов", "+992 90 100 10 26", "Бизнес", 9, 8, 3, 0, 91, "active", ptrInt(100), 9000, 2000, ""},
		{27, "Мактаби Нав", "Худжанд", "Мастура Каримова", "+992 92 200 20 27", "Бизнес", 3, 1, 1, 1, 40, "active", ptrInt(110), 7500, 2000, ""},
		{28, "Ситораи Шарқ", "Хорог", "Ситора Назарова", "+992 93 300 30 28", "Базовый", 5, 3, 2, 2, 33, "active", ptrInt(60), 1500, 300, ""},
		{29, "Бахт Эдьюкейшн", "Турсунзода", "Бахтиёр Назаров", "+992 90 100 10 29", "Про", 7, 12, 4, 1, 52, "active", ptrInt(75), 450, 800, ""},
	}
}
