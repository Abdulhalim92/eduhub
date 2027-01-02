package marketplace

import (
	"context"
	"net/url"
	"strings"

	"gorm.io/gorm"

	"github.com/line/eduhub-backend/internal/audit"
	"github.com/line/eduhub-backend/pkg/apierr"
)

// Пределы содержимого материала (BR-065).
const (
	maxMaterialURL  = 2000
	maxMaterialBody = 20000
	// FileKindMaterial — вид файла хранилища, прикладываемого к материалу курса.
	FileKindMaterial = "material"
)

// MaterialContentPatch — правка материала: nil — не менять, "" или 0 — очистить.
type MaterialContentPatch struct {
	Name   *string `json:"name"`
	URL    *string `json:"url"`
	Body   *string `json:"body"`
	FileID *int64  `json:"fileId"`
}

// materialFile — файл хранилища, который прикладывают к материалу.
type materialFile struct {
	CenterID int64
	Kind     string
	Status   string
	StaffID  *int64
	Name     string
}

// MaterialFile читает файл хранилища для проверки перед прикреплением к материалу.
func (r *Repository) MaterialFile(ctx context.Context, tx *gorm.DB, id int64) (*materialFile, error) {
	var f materialFile
	err := tx.WithContext(ctx).Raw(`SELECT center_id, kind, status, staff_id, name FROM files WHERE id = ?`, id).Scan(&f).Error
	if err != nil {
		return nil, err
	}
	if f.CenterID == 0 {
		return nil, nil
	}
	return &f, nil
}

// UpdateMaterialContent меняет название и содержимое материала курса (LRN-TCH-030, BR-065).
// Права — как на правку программы; версии не хранятся.
func (s *Service) UpdateMaterialContent(ctx context.Context, actor audit.Actor, id, materialID int64, caller Caller, p MaterialContentPatch) (CoursePage, error) {
	return s.editContent(ctx, actor, id, caller, func(c *Course) error {
		m := c.FindMaterial(materialID)
		if m == nil {
			return apierr.NotFound("Материал не найден")
		}
		fields := map[string]string{}
		next := *m
		if p.Name != nil {
			n := strings.TrimSpace(*p.Name)
			if r := len([]rune(n)); r < 2 || r > 100 {
				fields["name"] = "Название — от 2 до 100 символов"
			}
			next.Name = n
		}
		if p.URL != nil {
			u := strings.TrimSpace(*p.URL)
			if u != "" && !validMaterialURL(u) {
				fields["url"] = "Ссылка — только https://, до 2000 знаков"
			}
			next.URL = u
		}
		if p.Body != nil {
			b := strings.TrimSpace(*p.Body)
			if len([]rune(b)) > maxMaterialBody {
				fields["body"] = "Конспект — до 20 000 знаков"
			}
			next.Body = b
		}
		if p.FileID != nil {
			if *p.FileID == 0 {
				next.FileID, next.FileName = 0, ""
			} else if *p.FileID != m.FileID {
				name, msg, err := s.checkMaterialFile(ctx, c, caller, *p.FileID)
				if err != nil {
					return err
				}
				if msg != "" {
					fields["fileId"] = msg
				}
				next.FileID, next.FileName = *p.FileID, name
			}
		}
		if len(fields) > 0 {
			return apierr.Validation("Проверьте данные материала", fields)
		}
		*m = next
		return nil
	}, "Изменено содержимое материала")
}

// checkMaterialFile проверяет файл: загружен, вида material, в хранилище центра — владельца курса;
// преподаватель прикладывает только свой файл. Вторым значением — текст ошибки поля.
func (s *Service) checkMaterialFile(ctx context.Context, c *Course, caller Caller, fileID int64) (string, string, error) {
	if c.IsPlatform() {
		return "", "У курса платформы нет файла: укажите ссылку или конспект", nil
	}
	f, err := s.repo.MaterialFile(ctx, s.repo.DB(), fileID)
	if err != nil {
		return "", "", err
	}
	if f == nil || f.CenterID != *c.OwnerCenterID || f.Kind != FileKindMaterial || f.Status != "uploaded" {
		return "", "Файл не найден", nil
	}
	if caller.StaffID != nil && (f.StaffID == nil || *f.StaffID != *caller.StaffID) {
		return "", "Можно приложить только свой файл", nil
	}
	return f.Name, "", nil
}

func validMaterialURL(raw string) bool {
	if len(raw) > maxMaterialURL {
		return false
	}
	u, err := url.Parse(raw)
	return err == nil && u.Scheme == "https" && u.Host != ""
}
