package materials

import (
	"context"

	"github.com/line/eduhub-backend/pkg/apierr"
)

// StudentProgram — программа курса группы ученика только с видимыми материалами, без содержимого (BR-065).
func (s *Service) StudentProgram(ctx context.Context, centerID, groupID, courseID, studentID int64) (StudentProgramDTO, error) {
	out := StudentProgramDTO{Modules: []StudentModuleDTO{}}
	p, found, err := s.repo.Program(ctx, courseID)
	if err != nil || !found {
		return out, err
	}
	vis, err := s.repo.Visibility(ctx, groupID, courseID)
	if err != nil {
		return out, err
	}
	views, err := s.repo.Views(ctx, courseID, []int64{studentID})
	if err != nil {
		return out, err
	}
	opened := map[int64]bool{}
	for _, v := range views {
		opened[v.MaterialID] = true
	}
	today := s.today()
	for _, m := range p.Modules {
		md := StudentModuleDTO{ID: m.ID, Title: m.Title, Lessons: []StudentLessonDTO{}}
		for _, l := range m.Lessons {
			ld := StudentLessonDTO{ID: l.ID, Title: l.Title, Materials: []StudentMaterialDTO{}}
			for _, mat := range l.Materials {
				if v, ok := vis[mat.ID]; !visibleNow(v, ok, today) {
					continue
				}
				ld.Materials = append(ld.Materials, StudentMaterialDTO{ID: mat.ID, Type: mat.Type, Name: mat.Name, Size: mat.Size,
					HasContent: mat.HasContent(), Opened: opened[mat.ID]})
			}
			md.Lessons = append(md.Lessons, ld)
		}
		out.Modules = append(out.Modules, md)
	}
	return out, nil
}

// StudentMaterial — содержимое видимого ученику материала; первое открытие записывается один раз.
func (s *Service) StudentMaterial(ctx context.Context, centerID, groupID, courseID, studentID, materialID int64) (ContentDTO, error) {
	p, found, err := s.repo.Program(ctx, courseID)
	if err != nil {
		return ContentDTO{}, err
	}
	if !found {
		return ContentDTO{}, apierr.NotFound("Материал не найден")
	}
	mat, _ := locate(p, materialID)
	if mat == nil {
		return ContentDTO{}, apierr.NotFound("Материал не найден")
	}
	vis, err := s.repo.Visibility(ctx, groupID, courseID)
	if err != nil {
		return ContentDTO{}, err
	}
	if v, ok := vis[materialID]; !visibleNow(v, ok, s.today()) {
		return ContentDTO{}, apierr.NotFound("Материал не найден")
	}
	out, err := s.content(ctx, centerID, *mat)
	if err != nil {
		return ContentDTO{}, err
	}
	if err := s.repo.RecordView(ctx, centerID, studentID, courseID, materialID); err != nil {
		return ContentDTO{}, err
	}
	return out, nil
}
