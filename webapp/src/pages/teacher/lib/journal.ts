/* Черновик журнала занятия: отметки правятся на клиенте и уходят одним PUT …/attendance по кнопке «Сохранить».
   Правила (окно отметок BR-046, шкала оценок BR-057, «опоздал» ≥ 1 мин) проверяет сервер; клиент лишь не даёт ввести
   заведомо неверное и показывает ошибку сервера. */
import type { AttendanceEntry, AttendanceRow, AttendanceStatus } from '../api/types'

export type Draft = Record<number, AttendanceEntry>

/** Теги поведения (LRN-TCH-020). В данных тег хранится текстом по-русски (как в мобильном приложении), подпись — ключ i18n. */
export const TAGS = [
  { value: 'Отлично вёл себя', key: 'behaved', warning: false },
  { value: 'Активен на уроке', key: 'active', warning: false },
  { value: 'Помог группе', key: 'helped', warning: false },
  { value: 'Сдал ДЗ', key: 'homeworkDone', warning: false },
  { value: 'Отличная работа', key: 'greatWork', warning: false },
  { value: 'Мешал на уроке', key: 'disturbed', warning: true },
  { value: 'Не делал ДЗ', key: 'noHomework', warning: true },
  { value: 'Отвлекался (телефон)', key: 'phone', warning: true },
  { value: 'Без тетради', key: 'noNotebook', warning: true },
  { value: 'Ушёл раньше', key: 'leftEarly', warning: true },
] as const

/** Предел своего текста комментария в знаках (BR-063); проверяет и сервер. */
export const COMMENT_MAX = 500

/** Длина в знаках (кодовых точках), как считает сервер. */
export const commentLength = (text: string) => [...text.trim()].length

export type TagKey = (typeof TAGS)[number]['key']

/** «a, b, c» → список без пустых. */
export const parseTags = (raw: string) =>
  raw
    .split(',')
    .map(t => t.trim())
    .filter(Boolean)

export const joinTags = (tags: string[]) => tags.join(', ')

export const toggleTag = (raw: string, tag: string) => {
  const tags = parseTags(raw)
  return joinTags(tags.includes(tag) ? tags.filter(t => t !== tag) : [...tags, tag])
}

export const draftFrom = (rows: AttendanceRow[]): Draft =>
  Object.fromEntries(rows.map(r => [r.studentId, { studentId: r.studentId, status: r.status, lateMin: r.lateMin, grade: r.grade, tags: r.tags, comment: r.comment ?? '' }]))

const same = (a: AttendanceEntry, b: AttendanceEntry) =>
  a.status === b.status && (a.status !== 'late' || a.lateMin === b.lateMin) && a.grade === b.grade && parseTags(a.tags).join('|') === parseTags(b.tags).join('|') && a.comment.trim() === b.comment.trim()

/** Изменённые строки черновика относительно сервера — их и отправляем. */
export const changedEntries = (draft: Draft, rows: AttendanceRow[]): AttendanceEntry[] =>
  rows.flatMap(r => {
    const d = draft[r.studentId]
    if (!d) return []
    const base = { studentId: r.studentId, status: r.status, lateMin: r.lateMin, grade: r.grade, tags: r.tags, comment: r.comment ?? '' }
    return same(d, base) ? [] : [{ ...d, lateMin: d.status === 'late' ? d.lateMin : 0, comment: d.comment.trim() }]
  })

/** Строки, которые сервер отклонит: «опоздал» без минут. */
export const invalidLate = (draft: Draft) => Object.values(draft).filter(e => e.status === 'late' && !(e.lateMin >= 1))

/** Отправляемые строки с комментарием длиннее предела (сервер их отклонит). */
export const invalidComment = (entries: AttendanceEntry[]) => entries.filter(e => commentLength(e.comment) > COMMENT_MAX)

/** Отправляемые строки с оценкой вне текущей шкалы центра: неверный ввод или старая оценка по другой шкале (сервер их отклонит). */
export const invalidGrade = (entries: AttendanceEntry[], scale: number) => entries.filter(e => e.grade !== null && !(e.grade >= 0 && e.grade <= scale))

export function attendanceCounts(entries: AttendanceEntry[]) {
  const c: Record<AttendanceStatus, number> = { present: 0, late: 0, absent: 0, excused: 0 }
  for (const e of entries) c[e.status]++
  return c
}
