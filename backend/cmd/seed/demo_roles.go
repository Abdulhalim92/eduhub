package main

const (
	demoAdminPhone    = "+992900000007"
	demoCashierPhone  = "+992900000008"
	demoBranch2       = "Филиал «Шохмансур»"
	demoGroupBranch2  = "Английский A2 · Шохмансур"
	demoStaffAdminFIO = "Фируза Сафарова"
	demoStaffCashFIO  = "Бобур Давлатов"
)

// staffRoles заводит демо-администратора и демо-кассира основного филиала (BR-038): аккаунт, членство
// с филиалом, строка штата; второй филиал центра с группой. Идемпотентно (ON CONFLICT / NOT EXISTS).
func (e *demoEnv) staffRoles() {
	mainBranch := e.id("SELECT id FROM branches WHERE center_id = ? ORDER BY is_main DESC, id LIMIT 1", demoCenterID)
	if e.err != nil || mainBranch == 0 {
		return
	}
	e.exec(`INSERT INTO branches (center_id, name) VALUES (?, ?) ON CONFLICT (center_id, lower(name)) DO NOTHING`, demoCenterID, demoBranch2)
	branch2 := e.id("SELECT id FROM branches WHERE center_id = ? AND lower(name) = lower(?)", demoCenterID, demoBranch2)

	for _, p := range []struct{ phone, name, role string }{
		{demoAdminPhone, demoStaffAdminFIO, "admin"},
		{demoCashierPhone, demoStaffCashFIO, "cashier"},
	} {
		acc := e.account(p.phone, p.name)
		e.exec(`INSERT INTO memberships (account_id, tenant_id, role, status, branch_id, created_by) VALUES (?, ?, ?, 'active', ?, 'seed')
			ON CONFLICT (account_id, tenant_id, role) DO UPDATE SET branch_id = EXCLUDED.branch_id, status = 'active'`,
			acc, demoCenterID, p.role, mainBranch)
		e.exec(`INSERT INTO staff (center_id, name, role, phone, status, account_id)
			SELECT ?, ?, ?, ?, 'active', ? WHERE NOT EXISTS (SELECT 1 FROM staff WHERE center_id = ? AND role = ? AND phone = ?)`,
			demoCenterID, p.name, p.role, p.phone, acc, demoCenterID, p.role, p.phone)
	}

	if e.teacherID == 0 {
		return
	}
	e.exec(`INSERT INTO groups (center_id, name, course, branch_id, teacher_id, status, days, start_time, duration_min,
			hw_points, visit_points, exam_day, exam_points, capacity, starts_at, ends_at, price_somoni)
		SELECT ?, ?, 'Английский', ?, ?, 'active', '1,3', '12:00', 60, 5, 1, 5, 50, 12, ?, ?, 300
		WHERE NOT EXISTS (SELECT 1 FROM groups WHERE center_id = ? AND name = ?)`,
		demoCenterID, demoGroupBranch2, branch2, e.teacherID,
		e.today.AddDate(0, 0, -30), e.today.AddDate(0, 0, 120), demoCenterID, demoGroupBranch2)
}
