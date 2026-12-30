// Package messaging — личные сообщения (LRN-CHT-010, BR-049): диалог один на один между аккаунтами с общим
// центром, только текст. Переписку читают только два участника: маршрутов для кабинета центра, платформы и режима
// поддержки нет, текст сообщений не попадает в логи, аудит, ошибки и уведомления.
package messaging

import "time"

const (
	maxTextRunes  = 4000
	ratePerMinute = 30 // допущение Q-051
	defaultLimit  = 30
	maxLimit      = 100
)

// contactsSQL — люди с общим центром для аккаунта @a (Q-051). Отношение симметрично:
//   - сотрудники центра (владелец, администратор, кассир, преподаватель) видят друг друга;
//   - владелец, администратор и кассир видят учеников со своим входом и родителей центра, и наоборот;
//   - преподаватель видит учеников своих групп и их родителей, и наоборот;
//   - ученик видит одногруппников со своим входом.
//
// Ученик без своего входа (теневой профиль, students.account_id IS NULL) в выборку не попадает.
const contactsSQL = `
WITH me_staff AS (
    SELECT tenant_id AS center_id, role FROM memberships
     WHERE account_id = @a AND status = 'active' AND role IN ('owner', 'admin', 'cashier', 'teacher')
), me_office AS (
    SELECT center_id FROM me_staff WHERE role IN ('owner', 'admin', 'cashier')
), me_teacher_groups AS (
    SELECT g.id AS group_id FROM staff s JOIN groups g ON g.teacher_id = s.id AND g.center_id = s.center_id
     WHERE s.account_id = @a AND s.status = 'active'
), me_student AS (
    SELECT center_id, group_id FROM students WHERE account_id = @a AND status = 'active'
), me_family AS (
    SELECT center_id, group_id FROM me_student
    UNION
    SELECT st.center_id, st.group_id FROM student_guardians g JOIN students st ON st.id = g.student_id AND st.center_id = g.tenant_id
     WHERE g.account_id = @a AND g.status = 'active' AND st.status = 'active'
), c AS (
    SELECT m.account_id, m.tenant_id AS center_id, m.role FROM memberships m
      JOIN me_staff ms ON ms.center_id = m.tenant_id
     WHERE m.status = 'active' AND m.role IN ('owner', 'admin', 'cashier', 'teacher')
    UNION
    SELECT st.account_id, st.center_id, 'student' FROM students st JOIN me_office o ON o.center_id = st.center_id
     WHERE st.account_id IS NOT NULL AND st.status = 'active'
    UNION
    SELECT g.account_id, g.tenant_id, 'parent' FROM student_guardians g JOIN me_office o ON o.center_id = g.tenant_id
     WHERE g.status = 'active'
    UNION
    SELECT st.account_id, st.center_id, 'student' FROM students st JOIN me_teacher_groups tg ON tg.group_id = st.group_id
     WHERE st.account_id IS NOT NULL AND st.status = 'active'
    UNION
    SELECT g.account_id, g.tenant_id, 'parent' FROM student_guardians g
      JOIN students st ON st.id = g.student_id JOIN me_teacher_groups tg ON tg.group_id = st.group_id
     WHERE g.status = 'active' AND st.status = 'active'
    UNION
    SELECT m.account_id, m.tenant_id, m.role FROM memberships m JOIN (SELECT DISTINCT center_id FROM me_family) f ON f.center_id = m.tenant_id
     WHERE m.status = 'active' AND m.role IN ('owner', 'admin', 'cashier')
    UNION
    SELECT s.account_id, g.center_id, 'teacher' FROM groups g JOIN staff s ON s.id = g.teacher_id
      JOIN (SELECT DISTINCT group_id FROM me_family) f ON f.group_id = g.id
     WHERE s.account_id IS NOT NULL AND s.status = 'active'
    UNION
    SELECT st.account_id, st.center_id, 'student' FROM students st JOIN me_student ms ON ms.group_id = st.group_id
     WHERE st.account_id IS NOT NULL AND st.status = 'active'
)`

const unreadExpr = `(SELECT count(*) FROM messages m WHERE m.dialog_id = d.id AND m.sender_account_id <> @a
	AND m.id > COALESCE((SELECT r.last_read_message_id FROM dialog_reads r WHERE r.dialog_id = d.id AND r.account_id = @a), 0))`

// contactRow — роль собеседника в общем центре.
type contactRow struct {
	AccountID  int64  `gorm:"column:account_id"`
	CenterID   int64  `gorm:"column:center_id"`
	Role       string `gorm:"column:role"`
	CenterName string `gorm:"column:center_name"`
}

// peerRow — имя и ключ фото аккаунта.
type peerRow struct {
	ID        int64  `gorm:"column:id"`
	Name      string `gorm:"column:name"`
	AvatarKey string `gorm:"column:avatar_key"`
	IsStudent bool   `gorm:"column:is_student"`
}

// messageRow — строка messages.
type messageRow struct {
	ID        int64     `gorm:"column:id"`
	DialogID  int64     `gorm:"column:dialog_id"`
	Sender    int64     `gorm:"column:sender_account_id"`
	Text      string    `gorm:"column:text"`
	CreatedAt time.Time `gorm:"column:created_at"`
}
