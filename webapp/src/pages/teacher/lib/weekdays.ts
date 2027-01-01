/* Дни занятий группы: сервер отдаёт номера 0 (понедельник) … 6 (воскресенье). */
import type { DateFormats } from '@/lib/dates'

// 1 января 2024 — понедельник: от него берутся даты для названий дней недели
const MONDAY = new Date(2024, 0, 1)

export const weekdayName = (dates: DateFormats, d: number) => dates.weekdayShort(new Date(2024, 0, MONDAY.getDate() + d))

export const scheduleLabel = (dates: DateFormats, days: number[] | null, start: string) =>
  `${(days ?? []).map(d => weekdayName(dates, d)).join(', ')} · ${start}`
