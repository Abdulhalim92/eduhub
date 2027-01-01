/* Черновик теста для конструктора (по образцу quiz_builder_screen.dart). Только вопросы с автопроверкой (BR-048):
   один вариант, несколько вариантов, короткий ответ. Проверки здесь — подсказки до отправки; правило проверяет сервер. */
import type { CreateTestRequest, Question, QuestionType } from '../api/types'

export type DraftQuestion = {
  key: string
  type: QuestionType
  text: string
  options: string[]
  /** Индексы верных вариантов: для single — ровно один. */
  correct: number[]
  /** Эталоны короткого ответа через запятую. */
  answers: string
}

export type TestDraft = {
  title: string
  isExam: boolean
  /** datetime-local по Душанбе, '' — без срока. */
  deadline: string
  lessonId: number | null
  questions: DraftQuestion[]
}

let seq = 0
const key = () => `q${++seq}`

export const newQuestion = (type: QuestionType = 'single'): DraftQuestion => ({
  key: key(),
  type,
  text: '',
  options: type === 'short' ? [] : ['', ''],
  correct: type === 'single' ? [0] : [],
  answers: '',
})

export const newDraft = (): TestDraft => ({ title: '', isExam: false, deadline: '', lessonId: null, questions: [newQuestion()] })

/** Смена типа сохраняет текст и варианты; верные ответы приводятся к новому типу. */
export function changeType(q: DraftQuestion, type: QuestionType): DraftQuestion {
  const options = type === 'short' ? q.options : q.options.length >= 2 ? q.options : ['', '']
  const correct = type === 'single' ? [q.correct[0] ?? 0] : type === 'multi' ? q.correct : []
  return { ...q, type, options, correct }
}

export function toggleCorrect(q: DraftQuestion, i: number): DraftQuestion {
  if (q.type === 'single') return { ...q, correct: [i] }
  const has = q.correct.includes(i)
  return { ...q, correct: has ? q.correct.filter(c => c !== i) : [...q.correct, i].sort((a, b) => a - b) }
}

export function removeOption(q: DraftQuestion, i: number): DraftQuestion {
  const options = q.options.filter((_, j) => j !== i)
  const correct = q.correct.filter(c => c !== i).map(c => (c > i ? c - 1 : c))
  return { ...q, options, correct: q.type === 'single' && correct.length === 0 ? [0] : correct }
}

const splitAnswers = (s: string) =>
  s
    .split(',')
    .map(a => a.trim())
    .filter(Boolean)

export type QuestionProblem = 'text' | 'options' | 'correct' | 'answers'

export function questionProblem(q: DraftQuestion): QuestionProblem | null {
  if (!q.text.trim()) return 'text'
  if (q.type === 'short') return splitAnswers(q.answers).length ? null : 'answers'
  if (q.options.length < 2 || q.options.some(o => !o.trim())) return 'options'
  if (q.correct.length < 1) return 'correct'
  return null
}

export type DraftProblem = 'title' | 'noQuestions' | 'question'

export function draftProblem(d: TestDraft): DraftProblem | null {
  const n = [...d.title.trim()].length
  if (n < 3 || n > 120) return 'title'
  if (d.questions.length < 1) return 'noQuestions'
  if (d.questions.some(q => questionProblem(q))) return 'question'
  return null
}

/** Срок из поля datetime-local (время Душанбе, UTC+5) в ISO-строку с поясом. */
export const deadlineISO = (local: string) => (local ? `${local.length === 16 ? `${local}:00` : local}+05:00` : null)

function toQuestion(q: DraftQuestion): Question {
  const text = q.text.trim()
  if (q.type === 'short') return { type: 'short', text, correct: 0, answers: splitAnswers(q.answers) }
  const options = q.options.map(o => o.trim())
  if (q.type === 'multi') return { type: 'multi', text, options, correct: 0, correctMulti: q.correct }
  return { type: 'single', text, options, correct: q.correct[0] ?? 0 }
}

export const toRequest = (groupId: number, d: TestDraft): CreateTestRequest => ({
  groupId,
  lessonId: d.lessonId,
  title: d.title.trim(),
  isExam: d.isExam,
  deadline: deadlineISO(d.deadline),
  questions: d.questions.map(toQuestion),
})
