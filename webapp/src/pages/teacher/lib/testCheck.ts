/* Проверка ответа на вопрос теста на клиенте (предпросмотр «Как увидит ученик»), по правилам сервера (journal/answer.go):
   один вариант — совпадение номера, несколько — совпадение набора, короткий ответ — без учёта регистра и лишних пробелов. */
import type { Question } from '../api/types'

export type Answer = number | number[] | string | undefined

const normalize = (s: string) => s.toLowerCase().split(/\s+/).filter(Boolean).join(' ')

export function isRight(q: Question, a: Answer): boolean {
  if (q.type === 'short') return typeof a === 'string' && (q.answers ?? []).some(x => normalize(x) === normalize(a))
  if (q.type === 'multi') {
    const want = [...(q.correctMulti ?? [])].sort((x, y) => x - y)
    const got = Array.isArray(a) ? [...a].sort((x, y) => x - y) : []
    return want.length === got.length && want.every((v, i) => v === got[i])
  }
  return a === q.correct
}
