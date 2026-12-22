package main

import (
	"context"
	"testing"
)

func TestSeedBranches(t *testing.T) {
	db := tempSeedDB(t)
	ctx := context.Background()
	if err := seedPlans(ctx, db); err != nil {
		t.Fatal(err)
	}
	managerIDs, err := seedManagers(ctx, db)
	if err != nil {
		t.Fatal(err)
	}
	if err := seedCenters(ctx, db, managerIDs); err != nil {
		t.Fatal(err)
	}
	if err := seedModeration(ctx, db); err != nil {
		t.Fatal(err)
	}
	if err := seedCabinet(ctx, db); err != nil {
		t.Fatal(err)
	}
	for i := 0; i < 2; i++ {
		if err := seedBranches(ctx, db); err != nil {
			t.Fatal(err)
		}
	}
	count := func(q string) int64 {
		var n int64
		if err := db.Raw(q).Scan(&n).Error; err != nil {
			t.Fatal(err)
		}
		return n
	}
	if n := count("SELECT count(*) FROM groups WHERE branch_id IS NULL"); n != 0 {
		t.Fatalf("групп без филиала: %d", n)
	}
	if count("SELECT count(*) FROM branches") == 0 || count("SELECT count(*) FROM branches WHERE is_main") == 0 {
		t.Fatal("филиалы или главные не созданы")
	}
	if n := count("SELECT count(*) FROM (SELECT center_id FROM branches WHERE is_main GROUP BY center_id HAVING count(*) > 1) x"); n != 0 {
		t.Fatalf("центров с несколькими главными: %d", n)
	}
	if n := count("SELECT count(*) FROM groups g JOIN branches b ON b.id = g.branch_id WHERE b.center_id <> g.center_id"); n != 0 {
		t.Fatalf("группы ссылаются на чужие филиалы: %d", n)
	}
	if n := count("SELECT count(*) FROM branch_submissions WHERE branch_id IS NULL"); n != 0 {
		t.Fatalf("заявок без филиала: %d", n)
	}
}
