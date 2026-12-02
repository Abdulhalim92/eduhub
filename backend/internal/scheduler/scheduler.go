// Package scheduler запускает плановые задачи бэкенда из отдельного процесса cmd/worker:
// ежемесячные начисления (BR-029), сгорание баллов (BR-030) и пересчёт состояния подписки (BR-034).
// Лидер выбирается через PostgreSQL advisory lock (ADR 0010): при нескольких экземплярах воркера
// задачи выполняет только один, остальные пропускают прогон.
package scheduler

import (
	"context"
	"log/slog"
	"time"

	"gorm.io/gorm"
)

// Job — плановая задача с именем для логов.
type Job struct {
	Name string
	Run  func(ctx context.Context) error
}

// Scheduler периодически выполняет задачи под advisory-lock лидера.
type Scheduler struct {
	db       *gorm.DB
	jobs     []Job
	interval time.Duration
	lockKey  int64
	log      *slog.Logger
}

// New создаёт планировщик. lockKey — ключ advisory-lock лидера (общий для всех экземпляров воркера).
func New(db *gorm.DB, interval time.Duration, lockKey int64, jobs []Job) *Scheduler {
	return &Scheduler{db: db, jobs: jobs, interval: interval, lockKey: lockKey, log: slog.Default()}
}

// Run выполняет прогон сразу и затем каждые interval, пока не отменён ctx.
func (s *Scheduler) Run(ctx context.Context) {
	s.tick(ctx)
	t := time.NewTicker(s.interval)
	defer t.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-t.C:
			s.tick(ctx)
		}
	}
}

func (s *Scheduler) tick(ctx context.Context) {
	ran, err := s.RunOnce(ctx)
	switch {
	case err != nil:
		s.log.Error("scheduler run", "error", err)
	case !ran:
		s.log.Info("scheduler: не лидер, прогон пропущен")
	}
}

// RunOnce пытается стать лидером и, если удалось, выполняет все задачи один раз. Возвращает признак
// того, что прогон состоялся (этот экземпляр — лидер). Ошибка одной задачи не останавливает остальные
// и логируется; на следующем прогоне задача повторится.
func (s *Scheduler) RunOnce(ctx context.Context) (bool, error) {
	sqlDB, err := s.db.DB()
	if err != nil {
		return false, err
	}
	// Advisory-lock держится на выделенном соединении на время всего прогона (session-level), поэтому
	// берём отдельный conn из пула, а не произвольное соединение gorm.
	conn, err := sqlDB.Conn(ctx)
	if err != nil {
		return false, err
	}
	defer func() { _ = conn.Close() }()

	var locked bool
	if err := conn.QueryRowContext(ctx, "SELECT pg_try_advisory_lock($1)", s.lockKey).Scan(&locked); err != nil {
		return false, err
	}
	if !locked {
		return false, nil
	}
	// Снятие блокировки на фоновом контексте, чтобы сработало даже при отмене ctx.
	defer func() { _, _ = conn.ExecContext(context.Background(), "SELECT pg_advisory_unlock($1)", s.lockKey) }()

	for _, j := range s.jobs {
		if err := j.Run(ctx); err != nil {
			s.log.Error("scheduler job", "job", j.Name, "error", err)
			continue
		}
		s.log.Info("scheduler job done", "job", j.Name)
	}
	return true, nil
}
