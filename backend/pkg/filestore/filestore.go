// Package filestore абстрагирует объектное хранилище (ADR 0019): загрузка и скачивание по
// предподписанным ссылкам. Реальный S3-совместимый бэкенд подключается позже без смены контракта;
// пока — StubStorage с детерминированными URL для разработки и тестов.
package filestore

// Storage выдаёт предподписанные ссылки на загрузку и скачивание объекта по ключу
// и удаляет объект.
type Storage interface {
	UploadURL(key string) (string, error)
	DownloadURL(key string) (string, error)
	Delete(key string) error
}

// StubStorage — заглушка: возвращает фиктивные URL (без реального хранилища).
type StubStorage struct{}

// UploadURL возвращает ссылку для загрузки объекта.
func (StubStorage) UploadURL(key string) (string, error) { return "stub://upload/" + key, nil }

// DownloadURL возвращает ссылку для скачивания объекта.
func (StubStorage) DownloadURL(key string) (string, error) { return "stub://download/" + key, nil }

// Delete — заглушка без реального хранилища: удалять нечего.
func (StubStorage) Delete(key string) error { return nil }
