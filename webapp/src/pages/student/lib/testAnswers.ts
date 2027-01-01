/* Ответы ученика на тест (BR-048): один вариант — номер, несколько — массив номеров (точный набор), короткий ответ — строка.
   Балл считает сервер; здесь только «отвечено ли» и форма тела запроса. */
import type { QuestionType, SubmitAnswer } from '../api/types'

/** Пустой ответ для типа вопроса. */
export const emptyAnswer = (type: QuestionType): SubmitAnswer => (type === 'multi' ? [] : type === 'short' ? '' : null)

/** Ответ дан: выбран вариант, отмечен хотя бы один, введён непустой текст. */
export function isAnswered(a: SubmitAnswer): boolean {
  if (a === null) return false
  if (Array.isArray(a)) return a.length > 0
  if (typeof a === 'string') return a.trim() !== ''
  return true
}

/** Переключить вариант в ответе «несколько»: набор по возрастанию, без повторов. */
export function toggleOption(a: SubmitAnswer, option: number): number[] {
  const set = new Set(Array.isArray(a) ? a : [])
  if (set.has(option)) set.delete(option)
  else set.add(option)
  return [...set].sort((x, y) => x - y)
}

/** Тело сдачи: строки без лишних пробелов по краям, пустой ответ — null. */
export const toPayload = (answers: SubmitAnswer[]): SubmitAnswer[] =>
  answers.map(a => (!isAnswered(a) ? null : typeof a === 'string' ? a.trim() : a))
