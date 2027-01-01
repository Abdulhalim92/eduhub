/* Занятия из расписания: время окончания, ближайшее занятие, подпись статуса. */
import { isoDay, today } from '@/lib/dates'
import type { AttendanceStatus, LessonSlot } from '../types'

const toMinutes = (hhmm: string) => {
  const [h, m] = hhmm.split(':').map(Number)
  return (h || 0) * 60 + (m || 0)
}

const hhmm = (min: number) => `${String(Math.floor(min / 60) % 24).padStart(2, '0')}:${String(min % 60).padStart(2, '0')}`

/** «14:00» + 90 мин → «14:00–15:30». */
export const timeRange = (start: string, durationMin: number) => (durationMin > 0 ? `${start}–${hhmm(toMinutes(start) + durationMin)}` : start)

/** Ближайшее ещё не закончившееся занятие (сегодняшнее — пока не прошло его время). */
export function nextLesson(slots: LessonSlot[], durationMin: number, now = new Date()): LessonSlot | undefined {
  const day = isoDay(today())
  const nowMin = now.getHours() * 60 + now.getMinutes()
  return [...slots]
    .sort((a, b) => a.date.localeCompare(b.date) || a.startTime.localeCompare(b.startTime))
    .find(s => s.date > day || (s.date === day && s.status !== 'conducted' && toMinutes(s.startTime) + durationMin > nowMin))
}

/** Отметка посещаемости: ключ подписи и тон метки. */
export const attendanceStatus = (a: AttendanceStatus) =>
  ({
    present: { key: 'student.schedule.att.present', tone: 'emerald' },
    late: { key: 'student.schedule.att.late', tone: 'amber' },
    absent: { key: 'student.schedule.att.absent', tone: 'rose' },
    excused: { key: 'student.schedule.att.excused', tone: 'indigo' },
  } as const)[a]

/** Ключ подписи и тон метки статуса занятия. */
export const lessonStatus = (s: LessonSlot) =>
  s.status === 'conducted'
    ? ({ key: 'student.schedule.conducted', tone: 'emerald' } as const)
    : s.adHoc
      ? ({ key: 'student.schedule.extra', tone: 'amber' } as const)
      : ({ key: 'student.schedule.planned', tone: 'slate' } as const)
