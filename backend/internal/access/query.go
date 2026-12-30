package access

import (
	"context"

	"gorm.io/gorm"
)

// Фильтры выборок по филиалу (BR-038). Для владельца, SuperAdmin и внутренних вызовов без scope
// запрос возвращается без изменений; ограниченная роль без филиала получает пустую выборку (fail closed).
//
// Варианты *In принимают филиал явно (branch — значение BranchFilter): репозитории получают область роли
// аргументом от сервиса и не читают её из контекста. Варианты с ctx — для кода, где область берётся из запроса.

// Groups ограничивает выборку групп: col — колонка филиала (например, "branch_id" или "g.branch_id").
func Groups(ctx context.Context, q *gorm.DB, col string) *gorm.DB {
	return GroupsIn(q, BranchFilter(ctx), col)
}

// GroupsIn — то же, что Groups, с явным филиалом branch (значение BranchFilter: nil — без ограничения).
func GroupsIn(q *gorm.DB, branch *int64, col string) *gorm.DB {
	if branch == nil {
		return q
	}
	b := *branch
	return q.Where(col+" = ?", b)
}

// Students ограничивает выборку учеников: ученик виден, если его филиал совпадает либо его группа
// принадлежит филиалу. Ученик без филиала и без группы виден только владельцу. prefix — "" или "s.".
func Students(ctx context.Context, q *gorm.DB, prefix string) *gorm.DB {
	return StudentsIn(q, BranchFilter(ctx), prefix)
}

// StudentsIn — то же, что Students, с явным филиалом branch (значение BranchFilter: nil — без ограничения).
func StudentsIn(q *gorm.DB, branch *int64, prefix string) *gorm.DB {
	if branch == nil {
		return q
	}
	b := *branch
	return q.Where("("+prefix+"branch_id = ? OR "+prefix+"group_id IN (SELECT id FROM groups WHERE branch_id = ?))", b, b)
}

// Staff ограничивает выборку сотрудников: преподаватель — по своим группам филиала (либо без групп:
// только что назначенного), администратор и
// кассир — по активному членству филиала (связь по цифрам телефона). prefix — "" или "st.".
func Staff(ctx context.Context, q *gorm.DB, prefix string) *gorm.DB {
	return StaffIn(q, BranchFilter(ctx), prefix)
}

// StaffIn — то же, что Staff, с явным филиалом branch (значение BranchFilter: nil — без ограничения).
func StaffIn(q *gorm.DB, branch *int64, prefix string) *gorm.DB {
	if branch == nil {
		return q
	}
	b := *branch
	return q.Where("(("+prefix+"role = 'teacher' AND "+prefix+"id IN (SELECT teacher_id FROM groups WHERE branch_id = ? AND teacher_id IS NOT NULL)"+
		" OR "+prefix+"role = 'teacher' AND NOT EXISTS (SELECT 1 FROM groups gx WHERE gx.teacher_id = "+prefix+"id))"+
		" OR ("+prefix+"role IN ('admin', 'cashier') AND regexp_replace("+prefix+"phone, '\\D', '', 'g') IN ("+
		"SELECT regexp_replace(a.phone, '\\D', '', 'g') FROM memberships m JOIN accounts a ON a.id = m.account_id"+
		" WHERE m.tenant_id = "+prefix+"center_id AND m.branch_id = ? AND m.status = 'active')))", b, b)
}

// GroupRows ограничивает выборку строками групп филиала (занятия, посещаемость): col — колонка group_id.
func GroupRows(ctx context.Context, q *gorm.DB, col string) *gorm.DB {
	return GroupRowsIn(q, BranchFilter(ctx), col)
}

// GroupRowsIn — то же, что GroupRows, с явным филиалом branch (значение BranchFilter: nil — без ограничения).
func GroupRowsIn(q *gorm.DB, branch *int64, col string) *gorm.DB {
	if branch == nil {
		return q
	}
	b := *branch
	return q.Where(col+" IN (SELECT id FROM groups WHERE branch_id = ?)", b)
}

// Leads ограничивает выборку заявок: заявка без группы (без филиала) видна владельцу и всем
// администраторам центра, заявка с группой — администратору её филиала (BR-038).
func Leads(ctx context.Context, q *gorm.DB, col string) *gorm.DB {
	return LeadsIn(q, BranchFilter(ctx), col)
}

// LeadsIn — то же, что Leads, с явным филиалом branch (значение BranchFilter: nil — без ограничения).
func LeadsIn(q *gorm.DB, branch *int64, col string) *gorm.DB {
	if branch == nil {
		return q
	}
	b := *branch
	return q.Where("("+col+" IS NULL OR "+col+" IN (SELECT id FROM groups WHERE branch_id = ?))", b)
}
