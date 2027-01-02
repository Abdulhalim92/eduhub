// Кабинет центра: сотрудники, группы и ученики демо-центров.

package main

import (
	"context"
	"fmt"
	"github.com/line/eduhub-backend/internal/modules/branches"
	"log/slog"
	"time"

	"github.com/line/eduhub-backend/internal/modules/cabinet"
	"gorm.io/gorm"
)

var directionsList = []string{"Математика", "Английский язык", "Программирование", "Робототехника", "Подготовка к НЦТ", "Творчество", "Шахматы", "Музыка"}

var seedSchedules = []string{"0,2,4", "1,3,5", "0,3", "5,6"}

// seedCabinet наполняет профили и сотрудников всех центров, группы и учеников демо-центров 1–9.
func seedCabinet(ctx context.Context, db *gorm.DB) error {
	var n int64
	if err := db.WithContext(ctx).Table("center_profiles").Count(&n).Error; err != nil {
		return err
	}
	if n > 0 {
		slog.Info("cabinet seed skipped (profiles exist)")
		return nil
	}
	year := time.Now().Year()
	for _, s := range centerData() {
		dir := directionsList[s.id%int64(len(directionsList))]
		fy := year - 3 - int(s.id%8)
		prof := cabinet.CenterProfile{
			CenterID: s.id, Direction: dir, Description: "Учебный центр «" + s.name + "»: " + dir + " и смежные направления.",
			FoundedYear: &fy, Logo: fmt.Sprintf("src/assets/centers/logo-%d.svg", s.id), Banner: "src/assets/centers/banner-school.jpg",
		}
		if err := db.WithContext(ctx).Create(&prof).Error; err != nil {
			return err
		}
		// Сотрудники = staff_used: 1 администратор (если ≥2), остальные — преподаватели.
		// Роль «менеджер» центра не используется (ТЗ v2.5).
		used := s.staff
		if used == 0 {
			continue
		}
		admins := 0
		if used >= 2 {
			admins = 1
		}
		teachers := used - admins
		staffRows := make([]cabinet.Staff, 0, used)
		idx := 0
		add := func(role string, k int) {
			for j := 0; j < k; j++ {
				staffRows = append(staffRows, cabinet.Staff{
					CenterID: s.id, Name: staffFullName(s.id, idx), Role: role, Phone: fmt.Sprintf("+992 9%d %03d %02d %02d", s.id%10, 100+idx*7, 10+idx, 20+idx),
					Status: "active", HiredAt: time.Now().UTC().AddDate(0, 0, -(30 + idx*17)),
				})
				idx++
			}
		}
		add("teacher", teachers)
		add("admin", admins)
		if err := db.WithContext(ctx).Create(&staffRows).Error; err != nil {
			return err
		}
	}
	if err := bumpSequence(ctx, db, "staff"); err != nil {
		return err
	}

	// Группы и ученики для демо-центров 1–9.
	for cid := int64(1); cid <= 9; cid++ {
		if err := seedCenterGroups(ctx, db, cid); err != nil {
			return err
		}
	}
	if err := bumpSequence(ctx, db, "groups"); err != nil {
		return err
	}
	if err := bumpSequence(ctx, db, "students"); err != nil {
		return err
	}

	// Награды и автоправила coin для демо-центров 1–9.
	for cid := int64(1); cid <= 9; cid++ {
		rewards := []cabinet.Reward{
			{CenterID: cid, Name: "Скидка 10% на курс", Category: "Скидки", Price: 500, Status: "active"},
			{CenterID: cid, Name: "Фирменная футболка", Category: "Мерч", Price: 800, Status: "active", Description: "Футболка с логотипом центра, размер по запросу", Remaining: ptrInt(5)},
			{CenterID: cid, Name: "Тетрадь и ручка", Category: "Канцелярия", Price: 150, Status: "active", Description: "Тетрадь в клетку и шариковая ручка", Remaining: ptrInt(20)},
			{CenterID: cid, Name: "Экскурсия в лабораторию", Category: "Опыт", Price: 1200, Status: "archived"},
		}
		if err := db.WithContext(ctx).Create(&rewards).Error; err != nil {
			return err
		}
		rules := []cabinet.CoinRule{
			{CenterID: cid, Name: "Отличная посещаемость", Scope: "academy", Threshold: 90, Coin: 30, Active: true},
			{CenterID: cid, Name: "Отличная успеваемость по курсу", Scope: "course", Threshold: 80, Coin: 50, Active: false},
		}
		if err := db.WithContext(ctx).Create(&rules).Error; err != nil {
			return err
		}
	}
	if err := bumpSequence(ctx, db, "rewards"); err != nil {
		return err
	}
	if err := bumpSequence(ctx, db, "coin_rules"); err != nil {
		return err
	}
	slog.Info("cabinet seed done")
	return nil
}

// seedCenterGroups создаёт группы центра (две, при одном преподавателе — одну) по 12 учеников в филиале первой заявки центра
// или в местном филиале; без активных преподавателей ничего не делает.
func seedCenterGroups(ctx context.Context, db *gorm.DB, cid int64) error {
	var teacherIDs []int64
	if err := db.WithContext(ctx).Table("staff").Where("center_id = ? AND role = 'teacher' AND status = 'active'", cid).Order("id").Pluck("id", &teacherIDs).Error; err != nil {
		return err
	}
	if len(teacherIDs) == 0 {
		return nil
	}
	// Группа стоит в филиале первой заявки центра (seedModeration идёт раньше seedCabinet),
	// иначе фильтр по филиалу в кабинете не находит группы.
	var branchIDs []int64
	if err := db.WithContext(ctx).Table("branch_submissions").Where("center_id = ? AND branch_id IS NOT NULL", cid).
		Order("id").Limit(1).Pluck("branch_id", &branchIDs).Error; err != nil {
		return err
	}
	var branchID *int64
	if len(branchIDs) > 0 {
		branchID = &branchIDs[0]
	} else {
		var center struct{ City string }
		if err := db.WithContext(ctx).Table("centers").Select("city").Where("id = ?", cid).Scan(&center).Error; err != nil {
			return err
		}
		id, err := branches.EnsureID(ctx, db, cid, localBranch(cid, center.City))
		if err != nil {
			return err
		}
		branchID = id
	}
	titles := groupTitles(directionsList[cid%int64(len(directionsList))])
	groupCount := 2
	if len(teacherIDs) < 2 {
		groupCount = 1
	}
	for g := 0; g < groupCount; g++ {
		tid := teacherIDs[g%len(teacherIDs)]
		startsAt := time.Now().UTC().AddDate(0, 0, -60)
		endsAt := time.Now().UTC().AddDate(0, 0, 90)
		grp := cabinet.Group{
			CenterID: cid, Name: titles[g%len(titles)][0], Course: titles[g%len(titles)][1],
			BranchID: branchID, TeacherID: &tid, Status: "active", Days: seedSchedules[g%len(seedSchedules)],
			StartTime: fmt.Sprintf("%02d:00", 9+g*2), DurationMin: 90, HWPoints: 5, VisitPoints: 1, ExamDay: 5, ExamPoints: 50,
			Capacity: 16, StartsAt: &startsAt, EndsAt: &endsAt,
		}
		if err := db.WithContext(ctx).Create(&grp).Error; err != nil {
			return err
		}
		students := make([]cabinet.Student, 0, 12)
		for i := 0; i < 12; i++ {
			gid := grp.ID
			st := cabinet.Student{
				CenterID: cid, Name: studentName(cid, g*12+i), Phone: fmt.Sprintf("+992 9%d %03d %02d %02d", cid%10, 200+i*3, 30+i, 40+i),
				Status: "active", GroupID: &gid, JoinedAt: time.Now().UTC().AddDate(0, 0, -(10 + i*3)), Coin: 50 + i*10,
			}
			if i%13 == 5 {
				st.Status = "blocked"
			}
			students = append(students, st)
		}
		if err := db.WithContext(ctx).Create(&students).Error; err != nil {
			return err
		}
	}
	return nil
}
