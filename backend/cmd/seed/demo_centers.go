// Демо-доступ ко всем активным центрам, кроме демо-центра 1 (его наполняет seedDemo): штат, группы, прошедшие занятия
// с отметками и учётки — вход администратора по логину, преподаватель по телефону и логину, ученик и родитель по телефону.
// Пароль — demoPassword. Телефоны: +99290<центр, 2 цифры>0000<1 — ученик, 2 — родитель, 3 — преподаватель>.
// Шаг идемпотентен: недостающее дополняется, существующее не меняется. В production не выполняется.

package main

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"github.com/line/eduhub-backend/internal/config"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/gorm"
)

const (
	phoneStudent = 1
	phoneParent  = 2
	phoneTeacher = 3
)

// centerPhone — телефон демо-учётки центра cid (cid < 100).
func centerPhone(cid int64, kind int) string { return fmt.Sprintf("+99290%02d0000%d", cid, kind) }
func centerAdminLogin(cid int64) string      { return fmt.Sprintf("demo_center%d", cid) }
func centerTeacherLogin(cid int64) string    { return fmt.Sprintf("demo_teacher%d", cid) }

// demoCenterGradeScale — шкала оценок демо-центров (BR-057, значение по умолчанию у центра).
const demoCenterGradeScale = 5

func seedCenterAccess(ctx context.Context, db *gorm.DB, cfg config.Config) error {
	if cfg.IsProd() {
		slog.Info("center demo access skipped (production)")
		return nil
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(demoPassword), cfg.BcryptCost)
	if err != nil {
		return fmt.Errorf("center access: bcrypt: %w", err)
	}
	var centers []int64
	if err := db.WithContext(ctx).Raw("SELECT id FROM centers WHERE status = 'active' AND id <> ? AND id < 100 ORDER BY id", demoCenterID).
		Scan(&centers).Error; err != nil {
		return fmt.Errorf("center access: centers: %w", err)
	}
	now := time.Now().UTC()
	loc := now.In(tjt)
	today := time.Date(loc.Year(), loc.Month(), loc.Day(), 0, 0, 0, 0, time.UTC)
	for _, cid := range centers {
		err := db.WithContext(ctx).Transaction(func(tx *gorm.DB) error {
			c := &centerFill{demoEnv: &demoEnv{ctx: ctx, tx: tx, now: now, today: today, accounts: map[string]int64{}}, cid: cid}
			c.ensureStaff()
			if c.err == nil && c.id("SELECT count(*) FROM groups WHERE center_id = ?", cid) == 0 {
				if err := seedCenterGroups(ctx, tx, cid); err != nil {
					return err
				}
			}
			c.buildLessons()
			c.buildAccess(string(hash))
			return c.err
		})
		if err != nil {
			return fmt.Errorf("center access %d: %w", cid, err)
		}
	}
	slog.Info("center demo access seeded", "centers", len(centers), "password", demoPassword)
	return nil
}

// centerFill — наполнение одного центра; ошибки «липкие», как у demoEnv.
type centerFill struct {
	*demoEnv
	cid int64
}

func (c *centerFill) staffPhone(idx int) string {
	return fmt.Sprintf("+992 9%d %03d %02d %02d", c.cid%10, 500+idx*7, 10+idx%90, 20+idx%80)
}

// ensureStaff: в штате есть администратор и не меньше двух преподавателей.
func (c *centerFill) ensureStaff() {
	hired := c.now.AddDate(0, 0, -120)
	if c.id("SELECT count(*) FROM staff WHERE center_id = ? AND role = 'admin' AND status = 'active'", c.cid) == 0 {
		c.exec(`INSERT INTO staff (center_id, name, role, phone, status, hired_at) VALUES (?, ?, 'admin', ?, 'active', ?)`,
			c.cid, staffFullName(c.cid, 30), c.staffPhone(30), hired)
	}
	for i := c.id("SELECT count(*) FROM staff WHERE center_id = ? AND role = 'teacher' AND status = 'active'", c.cid); i < 2 && c.err == nil; i++ {
		c.exec(`INSERT INTO staff (center_id, name, role, phone, status, hired_at) VALUES (?, ?, 'teacher', ?, 'active', ?)`,
			c.cid, staffFullName(c.cid, 31+int(i)), c.staffPhone(31+int(i)), hired)
	}
}

type centerGroup struct {
	ID          int64
	TeacherID   int64
	Days        string
	StartTime   string
	DurationMin int
}

type centerStudent struct {
	ID       int64
	JoinedAt time.Time
}

// buildLessons: группам без занятий — проведённые занятия за последние 4 недели по дням расписания, с отметками.
func (c *centerFill) buildLessons() {
	var groups []centerGroup
	c.scan(&groups, `SELECT id, teacher_id, days, start_time, duration_min FROM groups
		WHERE center_id = ? AND status = 'active' AND teacher_id IS NOT NULL ORDER BY id`, c.cid)
	for gi, g := range groups {
		if c.err != nil || c.id("SELECT count(*) FROM lessons WHERE group_id = ?", g.ID) > 0 {
			continue
		}
		var students []centerStudent
		c.scan(&students, "SELECT id, joined_at FROM students WHERE group_id = ? AND status = 'active' ORDER BY id", g.ID)
		days := parseDays(g.Days)
		k := 0
		for d := c.today.AddDate(0, 0, -28); d.Before(c.today) && c.err == nil; d = d.AddDate(0, 0, 1) {
			if !containsInt(days, mondayIdx(d)) {
				continue
			}
			start := atTime(d, g.StartTime)
			lid := c.id(`INSERT INTO lessons (center_id, group_id, teacher_id, date, start_time, duration_min, status, ad_hoc, started_at, conducted_at)
				VALUES (?, ?, ?, ?, ?, ?, 'conducted', false, ?, ?) ON CONFLICT (group_id, date) DO NOTHING RETURNING id`,
				c.cid, g.ID, g.TeacherID, d, g.StartTime, g.DurationMin, start.Add(-3*time.Minute), start.Add(time.Duration(g.DurationMin+5)*time.Minute))
			if lid == 0 {
				continue
			}
			for i, s := range students {
				if s.JoinedAt.After(d.Add(24 * time.Hour)) {
					continue
				}
				c.mark(lid, s.ID, i, k, gi)
			}
			k++
		}
	}
}

// mark — отметка ученика: в основном присутствие и оценка 3–5 по шкале 5, изредка пропуск, уважительная причина, опоздание.
func (c *centerFill) mark(lessonID, studentID int64, i, k, gi int) {
	status, late := "present", 0
	switch (i*7 + k*3 + gi) % 12 {
	case 0:
		status = "absent"
	case 1:
		status = "excused"
	case 2:
		status, late = "late", 5+((i+k)%3)*5
	}
	var grade, scale *int
	tags := ""
	if status != "absent" && status != "excused" && (i+k)%3 != 0 {
		grade, scale = ptrInt(3+(i*5+k*7)%3), ptrInt(demoCenterGradeScale)
		switch {
		case status == "late":
			tags = "Опоздание"
		case *grade == 5:
			tags = "Активность"
		}
	}
	c.exec(`INSERT INTO attendance (lesson_id, student_id, status, late_min, grade, grade_scale, tags) VALUES (?, ?, ?, ?, ?, ?, ?)
		ON CONFLICT (lesson_id, student_id) DO NOTHING`, lessonID, studentID, status, late, grade, scale, tags)
}

func (c *centerFill) membership(accountID int64, role string) {
	c.exec(`INSERT INTO memberships (account_id, tenant_id, role, status, created_by) VALUES (?, ?, ?, 'active', 'seed')
		ON CONFLICT (account_id, tenant_id, role) DO NOTHING`, accountID, c.cid, role)
}

// studentFor — ученик, уже связанный с аккаунтом, иначе первый активный ученик группы без аккаунта.
func (c *centerFill) studentFor(groupID, accountID int64) (id int64, name string) {
	var row struct {
		ID   int64
		Name string
	}
	c.scan(&row, `SELECT id, name FROM students WHERE group_id = ? AND status = 'active' AND (account_id = ? OR account_id IS NULL)
		ORDER BY (account_id IS NULL), id LIMIT 1`, groupID, accountID)
	return row.ID, row.Name
}

// buildAccess: вход администратора, преподаватель первой группы, ученик первой группы и родитель двух учеников (из первой
// и второй группы, если групп две).
func (c *centerFill) buildAccess(hash string) {
	var admin string
	c.scan(&admin, "SELECT name FROM staff WHERE center_id = ? AND role = 'admin' AND status = 'active' ORDER BY id LIMIT 1", c.cid)
	c.exec(`INSERT INTO users (login, password_hash, role, name, tenant_id, must_change_password, active, password_changed_at)
		VALUES (?, ?, 'center_admin', ?, ?, false, true, now()) ON CONFLICT (login) DO NOTHING`, centerAdminLogin(c.cid), hash, admin, c.cid)

	var groups []centerGroup
	c.scan(&groups, "SELECT id, teacher_id FROM groups WHERE center_id = ? AND status = 'active' AND teacher_id IS NOT NULL ORDER BY id LIMIT 2", c.cid)
	if c.err != nil || len(groups) == 0 {
		return
	}

	var teacher string
	c.scan(&teacher, "SELECT name FROM staff WHERE id = ?", groups[0].TeacherID)
	tacc := c.account(centerPhone(c.cid, phoneTeacher), teacher)
	c.exec("UPDATE staff SET account_id = ?, updated_at = now() WHERE id = ? AND account_id IS NULL", tacc, groups[0].TeacherID)
	c.membership(tacc, "teacher")
	c.exec(`INSERT INTO access_credentials (owner_kind, owner_id, login, password_hash, must_change)
		VALUES ('staff', ?, ?, ?, false) ON CONFLICT DO NOTHING`, groups[0].TeacherID, centerTeacherLogin(c.cid), hash)

	sacc := c.account(centerPhone(c.cid, phoneStudent), "")
	sid, sname := c.studentFor(groups[0].ID, sacc)
	if sid == 0 {
		return
	}
	c.exec("UPDATE accounts SET display_name = ? WHERE id = ? AND display_name = ''", sname, sacc)
	c.exec("UPDATE students SET account_id = ?, updated_at = now() WHERE id = ?", sacc, sid)
	c.membership(sacc, "student")

	pacc := c.account(centerPhone(c.cid, phoneParent), parentName(sname))
	children := []int64{sid}
	var second int64
	if len(groups) > 1 {
		c.scan(&second, `SELECT s.id FROM students s LEFT JOIN student_guardians g ON g.student_id = s.id AND g.account_id = ?
			WHERE s.group_id = ? AND s.status = 'active' AND s.account_id IS NULL ORDER BY (g.id IS NULL), s.id LIMIT 1`, pacc, groups[1].ID)
	} else {
		c.scan(&second, `SELECT s.id FROM students s LEFT JOIN student_guardians g ON g.student_id = s.id AND g.account_id = ?
			WHERE s.group_id = ? AND s.status = 'active' AND s.id <> ? AND s.account_id IS NULL ORDER BY (g.id IS NULL), s.id LIMIT 1`, pacc, groups[0].ID, sid)
	}
	if second != 0 {
		children = append(children, second)
	}
	for _, child := range children {
		c.exec(`INSERT INTO student_guardians (tenant_id, student_id, account_id, relation, status, created_by)
			VALUES (?, ?, ?, 'Мать', 'active', 'seed') ON CONFLICT (student_id, account_id) DO NOTHING`, c.cid, child, pacc)
	}
	c.membership(pacc, "parent")
}
