/* ДЗ ученика и ребёнка: группа задания, можно ли сдать, подпись результата и файла. Фильтр, порядок и счётчики списка
   считает сервер; правила сдачи решает он же (BR-047): здесь — подсказки интерфейса, отказ сервера показывается его текстом. */
import type { BadgeTone } from '@/global/components/StatusBadge'
import type { LearnerHomework, SubmissionStatus } from './types'

export const HW_FILTERS = ['all', 'todo', 'review', 'done'] as const
export type HwFilter = (typeof HW_FILTERS)[number]

export const STATUS_TONE: Record<SubmissionStatus, BadgeTone> = { not_submitted: 'slate', submitted: 'amber', late: 'rose', reviewed: 'emerald', marked: 'emerald' }

const status = (h: LearnerHomework): SubmissionStatus => h.my?.status ?? 'not_submitted'

/** Группа задания: «сделать» (не сдано), «на проверке» (сдано, без оценки), «проверено». */
export function groupOf(h: LearnerHomework): Exclude<HwFilter, 'all'> {
  const s = status(h)
  if (s === 'reviewed' || s === 'marked') return 'done'
  if (s === 'submitted' || s === 'late') return 'review'
  return 'todo'
}

export const isOverdue = (h: LearnerHomework, now: Date) => h.deadline !== null && new Date(h.deadline).getTime() < now.getTime()

/** Онлайн-сдача открыта: не проверено и (срок не прошёл или центр принимает после срока). До проверки можно сдать заново. */
export const canSubmit = (h: LearnerHomework, now: Date) => h.mode === 'online' && groupOf(h) !== 'done' && (!isOverdue(h, now) || h.acceptLate)

/** Сдача сейчас будет «после срока». */
export const willBeLate = (h: LearnerHomework, now: Date) => canSubmit(h, now) && isOverdue(h, now)

/** Результат: «4 из 5» по шкале оценки (BR-057), «Сдал» / «Не сдал» или null. */
export function resultOf(h: LearnerHomework): { kind: 'grade'; grade: number; scale: number | null } | { kind: 'passed'; passed: boolean } | null {
  const my = h.my
  if (!my) return null
  if (my.grade !== null) return { kind: 'grade', grade: my.grade, scale: my.gradeScale }
  if (my.passed !== null) return { kind: 'passed', passed: my.passed }
  return null
}

/* ── файлы сдачи: до 3 файлов по 10 МБ (BR-058) ── */
export const MAX_FILES = 3
export const MAX_FILE_BYTES = 10 << 20
export const TEXT_MAX = 8000
export const ACCEPT = [
  'image/png',
  'image/jpeg',
  'application/pdf',
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
]

export type FileProblem = 'type' | 'size' | 'count'

/** Проверка выбранных файлов до загрузки: тип из списка сервера, размер, общее число (с уже выбранными). */
export function fileProblem(f: { type: string; size: number }, already: number): FileProblem | null {
  if (already >= MAX_FILES) return 'count'
  if (!ACCEPT.includes(f.type)) return 'type'
  if (f.size <= 0 || f.size > MAX_FILE_BYTES) return 'size'
  return null
}

/** Ответ не пустой: текст или файл; текст не длиннее 8000. */
export const answerProblem = (text: string, files: number): 'empty' | 'long' | null =>
  [...text].length > TEXT_MAX ? 'long' : !text.trim() && files === 0 ? 'empty' : null

/** Подпись файла сдачи: имя, а у файла без имени — тип (PDF, PNG, Word…). */
export function fileKind(contentType: string): string {
  if (contentType === 'application/pdf') return 'PDF'
  if (contentType === 'image/png') return 'PNG'
  if (contentType === 'image/jpeg') return 'JPEG'
  if (contentType.includes('word')) return 'Word'
  if (contentType.includes('spreadsheet')) return 'Excel'
  if (contentType.includes('presentation')) return 'PowerPoint'
  return contentType
}
