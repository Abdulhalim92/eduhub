/* Очередь проверки ДЗ (BR-047, BR-058): фильтр по состоянию, порядок «сначала ждут проверки, давно сданные выше»,
   шкала оценки центра и проверка формы задания. Правила решает сервер; здесь — порядок, подсказки и тело запроса. */
import type { BadgeTone } from '@/global/components/StatusBadge'
import type { CreateHomeworkRequest, HomeworkMode, HomeworkSubmission, SubmissionStatus } from '../api/types'
import { deadlineISO } from './testDraft'

export const SUB_TONE: Record<SubmissionStatus, BadgeTone> = { not_submitted: 'slate', submitted: 'amber', late: 'rose', reviewed: 'emerald', marked: 'emerald' }

export const FILTERS = ['all', 'pending', 'done', 'missing'] as const
export type SubFilter = (typeof FILTERS)[number]

/** Ждёт проверки: сдано (в срок или после) и ещё без оценки. */
export const isPending = (s: HomeworkSubmission) => s.status === 'submitted' || s.status === 'late'
const isDone = (s: HomeworkSubmission) => s.status === 'reviewed' || s.status === 'marked'

export function matches(s: HomeworkSubmission, f: SubFilter) {
  if (f === 'pending') return isPending(s)
  if (f === 'done') return isDone(s)
  if (f === 'missing') return s.status === 'not_submitted'
  return true
}

const rank = (s: HomeworkSubmission) => (isPending(s) ? 0 : isDone(s) ? 1 : 2)

/** Порядок: ждут проверки (раньше сданные — выше), проверенные, не сдавшие; внутри — по имени и id. */
export const sortQueue = (items: HomeworkSubmission[]) =>
  [...items].sort(
    (a, b) =>
      rank(a) - rank(b) ||
      (rank(a) === 0 ? (a.submittedAt ?? '').localeCompare(b.submittedAt ?? '') : 0) ||
      a.studentName.localeCompare(b.studentName) ||
      a.studentId - b.studentId,
  )

export const countBy = (items: HomeworkSubmission[]) => Object.fromEntries(FILTERS.map(f => [f, items.filter(s => matches(s, f)).length])) as Record<SubFilter, number>

/** Шкала центра для новой оценки: из занятия задания (точная, текущая), иначе null — тогда границы проверит сервер. */
export const gradeScaleOf = (lessonScale: number | undefined) => (lessonScale === 5 || lessonScale === 100 ? lessonScale : null)

/** Можно ли поставить оценку или отметку: online — только по сданной работе; teacher_mark — всегда. */
export const canReview = (mode: HomeworkMode, s: HomeworkSubmission) => mode === 'teacher_mark' || s.status !== 'not_submitted'

export type HomeworkDraft = { title: string; body: string; mode: HomeworkMode; deadline: string; lessonId: number | null; acceptLate: boolean }

export const newHomeworkDraft = (): HomeworkDraft => ({ title: '', body: '', mode: 'online', deadline: '', lessonId: null, acceptLate: true })

/** Ошибки формы до отправки (те же правила, что у сервера). */
export function homeworkProblems(d: HomeworkDraft): Partial<Record<'title' | 'body' | 'deadline', 'title' | 'body' | 'deadline'>> {
  const out: Partial<Record<'title' | 'body' | 'deadline', 'title' | 'body' | 'deadline'>> = {}
  const n = [...d.title.trim()].length
  if (n < 2 || n > 200) out.title = 'title'
  if ([...d.body].length > 4000) out.body = 'body'
  if (d.mode === 'online' && !d.deadline) out.deadline = 'deadline'
  return out
}

/** Тело запроса: срок — по Душанбе (+05:00) и только у онлайн-сдачи. */
export const homeworkRequest = (d: HomeworkDraft): CreateHomeworkRequest => ({
  title: d.title.trim(),
  body: d.body.trim(),
  mode: d.mode,
  deadline: d.mode === 'online' ? deadlineISO(d.deadline) : null,
  lessonId: d.lessonId,
  acceptLate: d.mode === 'online' ? d.acceptLate : true,
})
