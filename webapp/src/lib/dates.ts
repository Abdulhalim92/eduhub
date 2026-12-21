/* Даты для экранов приложения: дни недели и месяцы — на языке интерфейса (ru или tg), неделя — с понедельника.
   Дата занятия с сервера — «YYYY-MM-DD» без часового пояса: разбираем её как местную, иначе в UTC−N день съехал бы на вчера.
   Русский формат — Intl. Таджикского в Intl браузеров обычно нет (Chrome выводит английские названия), поэтому названия
   месяцев и дней для tg — свои. */
import { useTranslation } from 'react-i18next'

const pad = (n: number) => String(n).padStart(2, '0')

/** Местная дата → «YYYY-MM-DD». */
export const isoDay = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`

/** «YYYY-MM-DD» → местная полночь. */
export const parseDay = (s: string) => {
  const [y, m, d] = s.split('-').map(Number)
  return new Date(y, (m ?? 1) - 1, d ?? 1)
}

export const addDays = (d: Date, n: number) => new Date(d.getFullYear(), d.getMonth(), d.getDate() + n)

/** Понедельник недели, в которую входит дата. */
export const mondayOf = (d: Date) => addDays(d, -((d.getDay() + 6) % 7))

export const today = () => {
  const n = new Date()
  return new Date(n.getFullYear(), n.getMonth(), n.getDate())
}

const TG_MONTHS = ['январ', 'феврал', 'март', 'апрел', 'май', 'июн', 'июл', 'август', 'сентябр', 'октябр', 'ноябр', 'декабр']
const TG_WEEKDAYS = ['якшанбе', 'душанбе', 'сешанбе', 'чоршанбе', 'панҷшанбе', 'ҷумъа', 'шанбе'] // по Date.getDay(): 0 — воскресенье
const TG_WEEKDAYS_SHORT = ['яш', 'дш', 'сш', 'чш', 'пш', 'ҷм', 'шб']

export type DateFormats = {
  /** «5 декабря» */
  dayMonth: (d: Date) => string
  /** «понедельник, 5 декабря» */
  weekdayDay: (d: Date) => string
  /** «пн» */
  weekdayShort: (d: Date) => string
  /** «5 декабря 2026 г.» — момент с сервера (ISO со временем) */
  date: (iso: string) => string
  /** «5 декабря 2026 г., 14:05» */
  dateTime: (iso: string) => string
  /** «YYYY-MM» → «ноябрь 2026» */
  period: (p: string) => string
}

const isPeriod = (p: string) => /^\d{4}-\d{2}$/.test(p)

function ruFormats(): DateFormats {
  const fmt = (opts: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat('ru-RU', opts)
  const dayMonth = fmt({ day: 'numeric', month: 'long' })
  const weekdayDay = fmt({ weekday: 'long', day: 'numeric', month: 'long' })
  const weekdayShort = fmt({ weekday: 'short' })
  const dateTime = fmt({ day: 'numeric', month: 'long', year: 'numeric', hour: '2-digit', minute: '2-digit' })
  const date = fmt({ day: 'numeric', month: 'long', year: 'numeric' })
  const month = fmt({ month: 'long', year: 'numeric', timeZone: 'UTC' })
  return {
    dayMonth: d => dayMonth.format(d),
    weekdayDay: d => weekdayDay.format(d),
    weekdayShort: d => weekdayShort.format(d),
    date: iso => date.format(new Date(iso)),
    dateTime: iso => dateTime.format(new Date(iso)),
    period: p => (isPeriod(p) ? month.format(new Date(`${p}-01T00:00:00Z`)).replace(/\s?г\.$/, '') : p),
  }
}

const tgDayMonth = (d: Date) => `${d.getDate()} ${TG_MONTHS[d.getMonth()]}`
const tgFormats: DateFormats = {
  dayMonth: tgDayMonth,
  weekdayDay: d => `${TG_WEEKDAYS[d.getDay()]}, ${tgDayMonth(d)}`,
  weekdayShort: d => TG_WEEKDAYS_SHORT[d.getDay()],
  date: iso => {
    const d = new Date(iso)
    return `${tgDayMonth(d)} ${d.getFullYear()}`
  },
  dateTime: iso => {
    const d = new Date(iso)
    return `${tgDayMonth(d)} ${d.getFullYear()}, ${pad(d.getHours())}:${pad(d.getMinutes())}`
  },
  period: p => (isPeriod(p) ? `${TG_MONTHS[Number(p.slice(5, 7)) - 1]} ${p.slice(0, 4)}` : p),
}

const ru = ruFormats()

/** Форматтеры на языке интерфейса. */
export function useDates(): DateFormats {
  const { i18n } = useTranslation()
  return i18n.language === 'tg' ? tgFormats : ru
}
