/* Время занятий преподавателя. Дата и время слота с сервера — по Душанбе (UTC+5, без перехода на летнее время), а браузер
   может стоять в другом поясе: поэтому начало слота считается как момент с явным смещением +05:00, а «сегодня» — по Душанбе
   (сервер так же проверяет, что начать можно только сегодняшнее занятие). */
import { useEffect, useState } from 'react'
import type { ScheduleItem } from '../api/types'

const DUSHANBE_OFFSET_MS = 5 * 3600_000

/** Сегодня по Душанбе: «YYYY-MM-DD». */
export const dushanbeToday = (now = Date.now()) => new Date(now + DUSHANBE_OFFSET_MS).toISOString().slice(0, 10)

/** «YYYY-MM-DD» + n дней (календарно, без поясов). */
export const shiftDay = (iso: string, n: number) => {
  const d = new Date(`${iso}T00:00:00Z`)
  d.setUTCDate(d.getUTCDate() + n)
  return d.toISOString().slice(0, 10)
}

/** Момент начала слота, мс. */
export const slotStartMs = (date: string, startTime: string) => Date.parse(`${date}T${startTime}:00+05:00`)

/** «09:00» + 90 мин → «10:30». */
export const endTime = (startTime: string, durationMin: number) => {
  const [h, m] = startTime.split(':').map(Number)
  const total = (h * 60 + m + durationMin) % (24 * 60)
  return `${String(Math.floor(total / 60)).padStart(2, '0')}:${String(total % 60).padStart(2, '0')}`
}

/** «09:00–10:30» */
export const timeRange = (startTime: string, durationMin: number) => `${startTime}–${endTime(startTime, durationMin)}`

/** Текущее время, обновляется раз в intervalMs (таймер урока, «через 25 мин»). */
export function useNow(intervalMs: number) {
  const [now, setNow] = useState(() => Date.now())
  useEffect(() => {
    const id = window.setInterval(() => setNow(Date.now()), intervalMs)
    return () => window.clearInterval(id)
  }, [intervalMs])
  return now
}

/** Состояние строки «Уроки сегодня»: проведён, идёт, время прошло без «Начать урок», ближайший, позже. */
export type SlotState = 'done' | 'running' | 'unmarked' | 'next' | 'planned'

export const isRunning = (s: ScheduleItem) => s.status !== 'conducted' && s.startedAt !== null

/** Идущий урок, иначе ближайший не начатый (среди загруженных дней), иначе null. */
export function heroSlot(items: ScheduleItem[], now: number): { slot: ScheduleItem; running: boolean } | null {
  const running = items.find(isRunning)
  if (running) return { slot: running, running: true }
  const next = items
    .filter(s => s.status !== 'conducted' && slotStartMs(s.date, s.startTime) + s.durationMin * 60_000 > now)
    .sort((a, b) => slotStartMs(a.date, a.startTime) - slotStartMs(b.date, b.startTime))[0]
  return next ? { slot: next, running: false } : null
}

export function slotState(s: ScheduleItem, now: number, next: ScheduleItem | undefined): SlotState {
  if (s.status === 'conducted') return 'done'
  if (isRunning(s)) return 'running'
  if (slotStartMs(s.date, s.startTime) <= now) return 'unmarked'
  return s === next ? 'next' : 'planned'
}

/** Таймер урока: прошло от «Начать урок», плановая длительность, превышение (как в мобильном приложении). */
export function lessonTimer(startedAt: string, durationMin: number, now: number) {
  const elapsedSec = Math.max(0, Math.floor((now - Date.parse(startedAt)) / 1000))
  const plannedSec = Math.max(0, durationMin * 60)
  const overtimeSec = Math.max(0, elapsedSec - plannedSec)
  return {
    elapsedSec,
    plannedSec,
    overtimeSec,
    isOvertime: overtimeSec > 0,
    /** До планового конца не больше 5 минут. */
    isEndingSoon: overtimeSec === 0 && plannedSec - elapsedSec <= 5 * 60,
    progress: plannedSec === 0 ? 1 : Math.min(1, elapsedSec / plannedSec),
  }
}

const p2 = (n: number) => String(n).padStart(2, '0')

/** «00:38:12» */
export const formatClock = (sec: number) => `${p2(Math.floor(sec / 3600))}:${p2(Math.floor((sec % 3600) / 60))}:${p2(sec % 60)}`

/** «+03:15», от часа — «+1:03:15». */
export const formatOvertime = (sec: number) => {
  const h = Math.floor(sec / 3600)
  const rest = `${p2(Math.floor((sec % 3600) / 60))}:${p2(sec % 60)}`
  return h > 0 ? `+${h}:${rest}` : `+${rest}`
}

/** Местное время момента: «14:05» (момент с сервера показывается в поясе Душанбе). */
export const clockAt = (iso: string) => new Date(Date.parse(iso) + DUSHANBE_OFFSET_MS).toISOString().slice(11, 16)

const pad2 = (n: number) => String(n).padStart(2, '0')

/** Первый и последний день месяца со сдвигом offset от месяца base (YYYY-MM). */
export function monthRange(base: string, offset: number) {
  const [y, m] = base.split('-').map(Number)
  const first = new Date(y, m - 1 + offset, 1)
  const last = new Date(first.getFullYear(), first.getMonth() + 1, 0)
  const ym = `${first.getFullYear()}-${pad2(first.getMonth() + 1)}`
  return { period: ym, from: `${ym}-01`, to: `${ym}-${pad2(last.getDate())}` }
}
