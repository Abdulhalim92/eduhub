/* Правила ввода оплаты картой и заявки о переводе (CTR-FIN-060, CTR-FIN-065) — только для подсказки под полем:
   источник истины — сервер (ошибки приходят в fields). Суммы сравниваются в дирамах (lib/money). */
import type { BadgeTone } from '@/global/components/StatusBadge'
import { parseAmount, toDirams } from '@/lib/money'

export type AmountProblem = 'empty' | 'format' | 'positive' | 'min' | 'max'

/** Сумма оплаты: от 1 сомони; max — остаток долга (для оплаты картой), без max — без верхней границы. */
export function amountProblem(input: string, max?: number): { value: number; problem?: undefined } | { value?: undefined; problem: AmountProblem } {
  const r = parseAmount(input)
  if (r.error !== undefined) return { problem: r.error }
  if (toDirams(r.value) < 100) return { problem: 'min' }
  if (max !== undefined && toDirams(r.value) > toDirams(max)) return { problem: 'max' }
  return { value: r.value }
}

export const TX_MAX = 64

/** Номер транзакции: непустой, до 64 символов. */
export const txProblem = (s: string): 'empty' | 'long' | undefined => (s.trim() === '' ? 'empty' : [...s.trim()].length > TX_MAX ? 'long' : undefined)

/** Последние 4 цифры карты или кошелька. */
export const last4Problem = (s: string) => (/^\d{4}$/.test(s.trim()) ? undefined : 'format')

/** Дата перевода YYYY-MM-DD, не позже сегодняшнего дня (today — YYYY-MM-DD). */
export const dateProblem = (s: string, today: string): 'empty' | 'future' | undefined => (!/^\d{4}-\d{2}-\d{2}$/.test(s) ? 'empty' : s > today ? 'future' : undefined)

export const TRANSFER_TONE: Record<string, BadgeTone> = { pending: 'amber', confirmed: 'emerald', rejected: 'rose', withdrawn: 'slate' }
export const INTENT_TONE: Record<string, BadgeTone> = { created: 'amber', paid: 'emerald', failed: 'rose', expired: 'slate' }
