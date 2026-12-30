package journal

import (
	"context"
	"strconv"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
	"gorm.io/gorm"
)

// Шкалы оценок центра (LRN-TCH-020, BR-057).
const (
	GradeScale5   = 5
	GradeScale100 = 100
)

// GradeScaleDTO — шкала оценок центра.
type GradeScaleDTO struct {
	Scale int `json:"scale"` // 5 или 100
}

// GradeScaleRequest — тело PUT /centers/{id}/grade-scale.
type GradeScaleRequest struct {
	Scale int `json:"scale"`
}

// ValidGradeScale сообщает, допустима ли шкала.
func ValidGradeScale(scale int) bool { return scale == GradeScale5 || scale == GradeScale100 }

// checkGrade проверяет оценку по шкале центра: от 0 до шкалы; nil — оценки нет.
func checkGrade(grade *int, scale int) error {
	if grade == nil || (*grade >= 0 && *grade <= scale) {
		return nil
	}
	s := strconv.Itoa(scale)
	return apierr.Field("Оценка — от 0 до "+s, "grade", "0.."+s)
}

// GradeScale возвращает шкалу оценок центра.
func (s *Service) GradeScale(ctx context.Context, centerID int64) (GradeScaleDTO, error) {
	c, err := s.repo.Center(ctx, s.db, centerID)
	if err != nil {
		return GradeScaleDTO{}, err
	}
	return GradeScaleDTO{Scale: c.GradeScale}, nil
}

// SetGradeScale меняет шкалу оценок центра (только владелец, BR-057). Выставленные оценки
// не пересчитываются: у каждой сохранена шкала, по которой её поставили. Пишет аудит.
func (s *Service) SetGradeScale(ctx context.Context, actor audit.Actor, centerID int64, scale int) (GradeScaleDTO, error) {
	if !ValidGradeScale(scale) {
		return GradeScaleDTO{}, apierr.Field("Шкала оценок — 5 или 100 баллов", "scale", "5 | 100")
	}
	err := s.db.Transaction(func(tx *gorm.DB) error {
		c, err := s.repo.Center(ctx, tx, centerID)
		if err != nil {
			return err
		}
		if c.GradeScale == scale {
			return nil
		}
		if err := s.repo.SetGradeScale(ctx, tx, centerID, scale); err != nil {
			return err
		}
		return s.audit.Log(ctx, tx, audit.Event{
			Actor: actor, Action: "center.grade_scale_changed", EntityType: "center", EntityID: strconv.FormatInt(centerID, 10),
			EntityName: c.Name, Before: map[string]any{"scale": c.GradeScale}, After: map[string]any{"scale": scale},
			Reason: "Шкала оценок центра",
		})
	})
	if err != nil {
		return GradeScaleDTO{}, err
	}
	return GradeScaleDTO{Scale: scale}, nil
}
