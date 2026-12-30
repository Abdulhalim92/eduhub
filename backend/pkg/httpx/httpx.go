// Package httpx — общие помощники transport-слоя: единый формат ответов об
// ошибках (совместимый с фронтовым ApiError) и разбор пагинации.
package httpx

import (
	"bytes"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"reflect"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/gin-gonic/gin/binding"
	"github.com/line/eduhub-backend/pkg/apierr"
	"github.com/line/eduhub-backend/pkg/money"
)

// DefaultPageSize и MaxPageSize ограничивают пагинацию списков.
const (
	DefaultPageSize = 10
	MaxPageSize     = 100
)

// Fail отправляет доменную ошибку в формате {code, message, fields}.
// Любая не-apierr ошибка превращается в INTERNAL без утечки деталей наружу.
func Fail(c *gin.Context, err error) {
	var ae *apierr.Error
	if errors.As(err, &ae) {
		c.JSON(ae.HTTPStatus(), ae)
		return
	}
	c.JSON(http.StatusInternalServerError, &apierr.Error{
		Code:    apierr.CodeInternal,
		Message: "Внутренняя ошибка сервера",
	})
}

// BindError переводит ошибку разбора тела запроса в 400 VALIDATION единого формата.
// Если декодер знает поле (*json.UnmarshalTypeError: неверный тип или сумма money.Somoni
// с более чем двумя знаками), оно попадает в fields по JSON-имени — клиент подсветит поле.
func BindError(err error) *apierr.Error {
	var te *json.UnmarshalTypeError
	if errors.As(err, &te) && te.Field != "" {
		hint := "Неверный тип значения"
		if te.Type == reflect.TypeFor[money.Somoni]() {
			hint = "Сумма в сомони: число, не более двух знаков после запятой"
		}
		return apierr.Validation("Проверьте поля запроса", map[string]string{te.Field: hint})
	}
	return apierr.New(apierr.CodeValidation, "Некорректное тело запроса")
}

// ShouldBindJSON — замена gin ShouldBindJSON: разбирает тело тем же binding.JSON (теги binding
// сохраняются) и дописывает в ошибку суммы money.Somoni имя поля, которого декодер не сообщает.
func ShouldBindJSON(c *gin.Context, dst any) error {
	if c.Request.Body == nil {
		return binding.JSON.BindBody(nil, dst)
	}
	body, err := io.ReadAll(c.Request.Body)
	if err != nil {
		return err
	}
	if err := binding.JSON.BindBody(body, dst); err != nil {
		return locateMoneyField(err, body, dst)
	}
	return nil
}

// BindOptionalJSON разбирает необязательное тело: пустое тело — не ошибка,
// некорректное — 400 VALIDATION (как BindError). Возвращает false, если ответ уже отправлен.
func BindOptionalJSON(c *gin.Context, dst any) bool {
	if c.Request.Body == nil {
		return true
	}
	body, err := io.ReadAll(c.Request.Body)
	if err != nil {
		Fail(c, BindError(err))
		return false
	}
	if len(bytes.TrimSpace(body)) == 0 {
		return true
	}
	if err := json.Unmarshal(body, dst); err != nil {
		Fail(c, BindError(locateMoneyField(err, body, dst)))
		return false
	}
	return true
}

// locateMoneyField находит поле верхнего уровня типа money.Somoni, значение которого не разбирается,
// и записывает его JSON-имя в *json.UnmarshalTypeError.Field.
func locateMoneyField(err error, body []byte, dst any) error {
	var te *json.UnmarshalTypeError
	somoni := reflect.TypeFor[money.Somoni]()
	if !errors.As(err, &te) || te.Field != "" || te.Type != somoni {
		return err
	}
	var raw map[string]json.RawMessage
	if json.Unmarshal(body, &raw) != nil {
		return err
	}
	rt := reflect.TypeOf(dst)
	for rt != nil && rt.Kind() == reflect.Pointer {
		rt = rt.Elem()
	}
	if rt == nil || rt.Kind() != reflect.Struct {
		return err
	}
	for i := 0; i < rt.NumField(); i++ {
		f := rt.Field(i)
		ft := f.Type
		if ft.Kind() == reflect.Pointer {
			ft = ft.Elem()
		}
		if ft != somoni {
			continue
		}
		name := strings.Split(f.Tag.Get("json"), ",")[0]
		if name == "" {
			name = f.Name
		}
		v, ok := raw[name]
		if !ok {
			continue
		}
		var s money.Somoni
		if s.UnmarshalJSON(v) != nil {
			te.Field = name
			return te
		}
	}
	return err
}

// OK отправляет успешный ответ 200 с телом.
func OK(c *gin.Context, body any) {
	c.JSON(http.StatusOK, body)
}

// Reply отправляет результат вызова сервиса: ошибку — в формате {code, message, fields}, иначе 200 с телом.
func Reply(c *gin.Context, body any, err error) {
	if err != nil {
		Fail(c, err)
		return
	}
	OK(c, body)
}

// BindJSON разбирает тело запроса в dst; при ошибке отвечает 400 с полями и возвращает false.
func BindJSON(c *gin.Context, dst any) bool {
	if err := ShouldBindJSON(c, dst); err != nil {
		Fail(c, BindError(err))
		return false
	}
	return true
}

// IDParam — положительный целый идентификатор из параметра пути name; иначе отвечает 400 и возвращает false.
func IDParam(c *gin.Context, name string) (int64, bool) {
	id, err := strconv.ParseInt(c.Param(name), 10, 64)
	if err != nil || id <= 0 {
		Fail(c, apierr.New(apierr.CodeValidation, "Некорректный идентификатор"))
		return 0, false
	}
	return id, true
}

// Page — разобранные параметры пагинации.
type Page struct {
	Page     int
	PageSize int
}

// Offset — сдвиг для SQL LIMIT/OFFSET.
func (p Page) Offset() int { return (p.Page - 1) * p.PageSize }

// ParsePage читает query-параметры page и pageSize с безопасными границами.
func ParsePage(c *gin.Context) Page {
	page := atoiDefault(c.Query("page"), 1)
	if page < 1 {
		page = 1
	}
	size := atoiDefault(c.Query("pageSize"), DefaultPageSize)
	if size < 1 {
		size = DefaultPageSize
	}
	if size > MaxPageSize {
		size = MaxPageSize
	}
	return Page{Page: page, PageSize: size}
}

func atoiDefault(s string, def int) int {
	if s == "" {
		return def
	}
	n, err := strconv.Atoi(s)
	if err != nil {
		return def
	}
	return n
}
