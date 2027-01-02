/* Расписание недели преподавателя (по образцу core/journal/schedule_logic.dart мобильного приложения): неделя Пн–Вс,
   переходы между соседними уроками дня — «окно» от 30 минут, короткий переход в другой филиал до 20 минут, накладка;
   сводка нагрузки. Чистые функции над слотами сервера; даты — «YYYY-MM-DD» по Душанбе. Расписание приходит по активному
   центру сессии, поэтому накладки ищутся внутри этого центра. */
import type { ScheduleItem } from '../api/types'
import { shiftDay } from './time'

/** Понедельник недели, в которую попадает дата. */
export function weekStart(iso: string) {
  const wd = (new Date(`${iso}T00:00:00Z`).getUTCDay() + 6) % 7
  return shiftDay(iso, -wd)
}

export const isWeekStart = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(`${v}T00:00:00Z`)) && weekStart(v) === v

export const weekDays = (monday: string) => Array.from({ length: 7 }, (_, i) => shiftDay(monday, i))

export const toMin = (hhmm: string) => {
  const [h, m] = hhmm.split(':').map(Number)
  return h * 60 + m
}

export type Transition =
  | { kind: 'window'; minutes: number }
  | { kind: 'move'; minutes: number; from: string; to: string }
  | { kind: 'overlap'; minutes: number }

/** Переход от prev к next (один день, next начинается не раньше prev). branchOf — филиал группы или "". */
export function transition(prev: ScheduleItem, next: ScheduleItem, branchOf: (groupId: number) => string): Transition | null {
  if (prev.date !== next.date) return null
  const gap = toMin(next.startTime) - (toMin(prev.startTime) + prev.durationMin)
  if (gap < 0) return { kind: 'overlap', minutes: -gap }
  const from = branchOf(prev.groupId)
  const to = branchOf(next.groupId)
  if (gap <= 20 && from && to && from !== to) return { kind: 'move', minutes: gap, from, to }
  if (gap >= 30) return { kind: 'window', minutes: gap }
  return null
}

const byStart = (a: ScheduleItem, b: ScheduleItem) => a.date.localeCompare(b.date) || a.startTime.localeCompare(b.startTime) || a.groupId - b.groupId

/** Слоты дня по времени с переходом перед каждым (у первого — null). */
export function dayPlan(items: ScheduleItem[], branchOf: (groupId: number) => string) {
  const sorted = [...items].sort(byStart)
  return sorted.map((slot, i) => ({ slot, before: i > 0 ? transition(sorted[i - 1], slot, branchOf) : null }))
}

export interface WeekSummary {
  lessons: number
  conducted: number
  minutes: number
  groups: number
  windows: number
  overlaps: number
}

export function summarize(items: ScheduleItem[], branchOf: (groupId: number) => string): WeekSummary {
  let windows = 0
  let overlaps = 0
  const days = new Map<string, ScheduleItem[]>()
  for (const s of items) days.set(s.date, [...(days.get(s.date) ?? []), s])
  for (const day of days.values())
    for (const { before } of dayPlan(day, branchOf)) {
      if (before?.kind === 'window') windows++
      if (before?.kind === 'overlap') overlaps++
    }
  return {
    lessons: items.length,
    conducted: items.filter(s => s.status === 'conducted').length,
    minutes: items.reduce((m, s) => m + s.durationMin, 0),
    groups: new Set(items.map(s => s.groupId)).size,
    windows,
    overlaps,
  }
}

/** Границы таймлайна недели в минутах: от часа начала первого урока до часа конца последнего (не меньше 4 часов). */
export function timelineBounds(items: ScheduleItem[]) {
  if (items.length === 0) return { from: 9 * 60, to: 18 * 60 }
  const from = Math.floor(Math.min(...items.map(s => toMin(s.startTime))) / 60) * 60
  const to = Math.ceil(Math.max(...items.map(s => toMin(s.startTime) + s.durationMin)) / 60) * 60
  return { from, to: Math.max(to, from + 240) }
}
