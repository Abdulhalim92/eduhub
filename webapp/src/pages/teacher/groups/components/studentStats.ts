/* Подписи показателей ученика (BR-062): «—», если отметок или оценок нет. */
import type { TFunction } from 'i18next'

type Stats = { attendancePct: number | null; avgGradePct: number | null; points: number }

export const pctText = (v: number | null) => (v === null ? '—' : `${v}%`)

/** «Посещаемость 78% · Средняя 82% · Баллы 29». */
export const statsLine = (t: TFunction, s: Stats) =>
  [t('teacher.student.attendanceShort', { v: pctText(s.attendancePct) }), t('teacher.student.avgShort', { v: pctText(s.avgGradePct) }), t('teacher.student.pointsShort', { v: s.points })].join(' · ')
