/* Доход преподавателя: месяцы «YYYY-MM» по Душанбе, границы месяца для справки в PDF и разбивка начислений по схемам.
   Суммы складываются в дирамах (lib/money), итог месяца к выплате берётся с сервера, а не пересчитывается здесь. */
import { sumMoney } from '@/lib/money'
import { isPeriod } from '@/lib/period'
import type { SalaryAccrual, SalaryEntry, SalaryMonth } from '../api/types'
import { dushanbeToday } from './time'

const pad2 = (n: number) => String(n).padStart(2, '0')

/** Текущий месяц по Душанбе. */
export const dushanbePeriod = (now = Date.now()) => dushanbeToday(now).slice(0, 7)

/** «2026-11» + n месяцев. */
export function shiftPeriod(period: string, n: number) {
  const [y, m] = period.split('-').map(Number)
  const total = y * 12 + (m - 1) + n
  return `${Math.floor(total / 12)}-${pad2((total % 12) + 1)}`
}

/** Месяц из адреса: неверный или будущий — текущий. */
export const safePeriod = (value: string | null, current: string) => (value && isPeriod(value) && value <= current ? value : current)

/** n месяцев, заканчивая to (по возрастанию). */
export const lastMonths = (to: string, n: number) => Array.from({ length: n }, (_, i) => shiftPeriod(to, i - n + 1))

/** Первый и последний день месяцев «from…to» — формат дат справки в PDF. */
export function periodDays(from: string, to: string) {
  const [y, m] = to.split('-').map(Number)
  const last = new Date(Date.UTC(y, m, 0)).getUTCDate()
  return { from: `${from}-01`, to: `${to}-${pad2(last)}` }
}

/** Строки графика за months: месяцы без данных сервера — нули. max — для высоты столбцов (не меньше 1). */
export function monthBars(months: string[], items: SalaryMonth[]) {
  const byPeriod = new Map(items.map(i => [i.period, i]))
  const rows = months.map(period => {
    const m = byPeriod.get(period)
    return { period, net: m?.net ?? 0, paid: m?.paid ?? 0, status: m?.status ?? null }
  })
  return { rows, max: Math.max(1, ...rows.map(r => Math.max(r.net, r.paid))) }
}

export type SchemeShare = { scheme: string; total: number; count: number; pct: number }
export type GroupShare = { groupId: number; name: string; total: number; count: number; pct: number }

/** Доли начислений по ключу: сумма, число занятий, доля в % (целые, в сумме 100). Порядок — по убыванию суммы, затем по ключу. */
function sharesBy(accruals: SalaryAccrual[], keyOf: (a: SalaryAccrual) => string) {
  const groups = new Map<string, number[]>()
  for (const a of accruals) groups.set(keyOf(a), [...(groups.get(keyOf(a)) ?? []), a.amount])
  const total = sumMoney(accruals.map(a => a.amount))
  const rows = [...groups].map(([key, amounts]) => ({ key, total: sumMoney(amounts), count: amounts.length, pct: 0 }))
  rows.sort((a, b) => b.total - a.total || a.key.localeCompare(b.key))
  if (total <= 0) return rows
  // метод наибольшего остатка: целые проценты в сумме дают ровно 100
  const raw = rows.map(r => (r.total / total) * 100)
  const floors = raw.map(Math.floor)
  let rest = 100 - floors.reduce((s, v) => s + v, 0)
  const order = raw.map((v, i) => ({ i, frac: v - floors[i] })).sort((a, b) => b.frac - a.frac || a.i - b.i)
  for (const { i } of order) {
    if (rest <= 0) break
    floors[i] += 1
    rest -= 1
  }
  return rows.map((r, i) => ({ ...r, pct: floors[i] }))
}

/** Начисления по схемам. */
export const schemeShares = (accruals: SalaryAccrual[]): SchemeShare[] =>
  sharesBy(accruals, a => a.schemeType).map(({ key, ...r }) => ({ scheme: key, ...r }))

/** Начисления по группам (CTR-PAY-010): название — из начисления. */
export function groupShares(accruals: SalaryAccrual[]): GroupShare[] {
  const names = new Map(accruals.map(a => [String(a.groupId), a.groupName]))
  return sharesBy(accruals, a => String(a.groupId)).map(({ key, ...r }) => ({ groupId: Number(key), name: names.get(key) ?? '', ...r }))
}

/** Знак ручной записи в итоге: премия +, аванс и штраф −. */
export const entrySign = (e: Pick<SalaryEntry, 'kind'>) => (e.kind === 'bonus' ? 1 : -1)

/** Сумма начислений за занятия. */
export const accrualsTotal = (accruals: SalaryAccrual[]) => sumMoney(accruals.map(a => a.amount))

/** Период дохода длиннее месяца: квартал, год или произвольный диапазон месяцев. */
export type PeriodKind = 'quarter' | 'year' | 'range'
export const PERIOD_MAX_MONTHS = 12

/** Квартал, в который входит месяц: «2026-11» → 2026-10…2026-12. */
export function quarterOf(period: string) {
  const [y, m] = period.split('-').map(Number)
  const first = Math.floor((m - 1) / 3) * 3 + 1
  return { from: `${y}-${pad2(first)}`, to: `${y}-${pad2(first + 2)}` }
}

/** Календарный год месяца. */
export const yearOf = (period: string) => ({ from: `${period.slice(0, 4)}-01`, to: `${period.slice(0, 4)}-12` })

/** Месяцы from…to включительно по возрастанию; пусто, если from позже to. */
export function monthsBetween(from: string, to: string) {
  const out: string[] = []
  for (let p = from; p <= to && out.length <= 240; p = shiftPeriod(p, 1)) out.push(p)
  return out
}

/** Почему диапазон нельзя показать, или null: порядок месяцев, будущее, длиннее 12 месяцев. */
export function rangeProblem(from: string, to: string, current: string): 'order' | 'future' | 'tooLong' | null {
  if (!isPeriod(from) || !isPeriod(to) || from > to) return 'order'
  if (to > current) return 'future'
  if (monthsBetween(from, to).length > PERIOD_MAX_MONTHS) return 'tooLong'
  return null
}

/** Итоги периода по месяцам сервера: начислено к выплате, выплачено, остаток (в дирамах, без потерь). */
export function periodTotals(items: SalaryMonth[]) {
  const net = sumMoney(items.map(i => i.net))
  const paid = sumMoney(items.map(i => i.paid))
  return { net, paid, rest: sumMoney([net, -paid]) }
}
