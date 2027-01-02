package notify

import (
	"strings"

	"github.com/line/eduhub-backend/pkg/apierr"
)

// templates — реестр шаблонов уведомлений: ключ → {ru, tg} с плейсхолдерами {{name}} (SYS-I18-020).
// Строки интерфейса не в коде вызова, а здесь (единый реестр); расширяется по шагам 4.5.
var templates = map[string]map[string]string{
	"payment.accepted": {
		"ru": "Платёж принят: {{amount}} сомони.",
		"tg": "Пардохт қабул шуд: {{amount}} сомонӣ.",
	},
	"charge.overdue": {
		"ru": "Долг за {{period}} просрочен: {{amount}} сомони.",
		"tg": "Қарз барои {{period}} гузашт: {{amount}} сомонӣ.",
	},
	"invoice.reminder": {
		"ru": "Напоминание: счёт на {{amount}} сомони просрочен (срок {{due}}). Оплатите в разделе «Баланс и счета».",
		"tg": "Ёдрас: ҳисоб ба маблағи {{amount}} сомонӣ гузашт (мӯҳлат {{due}}). Дар бахши «Баланс ва ҳисобҳо» пардохт кунед.",
	},
	"center.downgraded": {
		"ru": "Подписка не оплачена: центр переведён на тариф «Старт». Приостановлено сотрудников: {{staff}}, филиалов: {{branches}}. Оплатите тариф, чтобы вернуть доступ.",
		"tg": "Обуна пардохт нашуд: марказ ба тарифи «Старт» гузаронида шуд. Корманд қатъ шуд: {{staff}}, филиал: {{branches}}. Барои баргардонидани дастрасӣ тарифро пардохт кунед.",
	},
	"security.alert": {
		"ru": "Сигнал безопасности: {{kind}}.",
		"tg": "Огоҳии амният: {{kind}}.",
	},
	"moderation.published": {
		"ru": "Филиал «{{branch}}» опубликован в каталоге.",
		"tg": "Филиали «{{branch}}» дар каталог нашр шуд.",
	},
	"moderation.returned": {
		"ru": "Филиал «{{branch}}» возвращён на доработку: {{reason}}.",
		"tg": "Филиали «{{branch}}» барои ислоҳ баргардонда шуд: {{reason}}.",
	},
	"chat.message": {
		"ru": "Новое сообщение от {{from}}",
		"tg": "Паёми нав аз {{from}}",
	},
	"rating.low": {
		"ru": "Низкая оценка ({{stars}} из 5): {{object}}. {{comment}}",
		"tg": "Баҳои паст ({{stars}} аз 5): {{object}}. {{comment}}",
	},
	"journal.comment": {
		"ru": "Комментарий преподавателя · {{student}}, {{group}}, {{date}}: {{text}}",
		"tg": "Шарҳи омӯзгор · {{student}}, {{group}}, {{date}}: {{text}}",
	},
	"journal.remark": {
		"ru": "Замечание ученику {{student}} ({{group}}, {{date}}): {{remarks}}",
		"tg": "Эрод ба хонанда {{student}} ({{group}}, {{date}}): {{remarks}}",
	},
	"material.reminder": {
		"ru": "Откройте материал «{{material}}» ({{group}})",
		"tg": "Маводи «{{material}}»-ро кушоед ({{group}})",
	},
	"moderation.rejected": {
		"ru": "Филиал «{{branch}}» отклонён: {{reason}}.",
		"tg": "Филиали «{{branch}}» рад карда шуд: {{reason}}.",
	},
}

// render подставляет данные в шаблон на нужном языке (неизвестная локаль → ru).
func render(templateKey, lang string, data map[string]string) (string, error) {
	byLang, ok := templates[templateKey]
	if !ok {
		return "", apierr.New(apierr.CodeInternal, "Неизвестный шаблон уведомления: "+templateKey)
	}
	tpl, ok := byLang[lang]
	if !ok {
		tpl = byLang["ru"]
	}
	for k, v := range data {
		tpl = strings.ReplaceAll(tpl, "{{"+k+"}}", v)
	}
	return tpl, nil
}
