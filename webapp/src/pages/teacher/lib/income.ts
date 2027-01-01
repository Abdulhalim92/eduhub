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

/** Начисления по схемам: сумма, число занятий, доля в % (целые, в сумме 100). Порядок — по убыванию суммы, затем по названию. */
export function schemeShares(accruals: SalaryAccrual[]): SchemeShare[] {
  const groups = new Map<string, number[]>()
  for (const a of accruals) groups.set(a.schemeType, [...(groups.get(a.schemeType) ?? []), a.amount])
  const total = sumMoney(accruals.map(a => a.amount))
  const rows = [...groups].map(([scheme, amounts]) => ({ scheme, total: sumMoney(amounts), count: amounts.length, pct: 0 }))
  rows.sort((a, b) => b.total - a.total || a.scheme.localeCompare(b.scheme))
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

/** Знак ручной записи в итоге: премия +, аванс и штраф −. */
export const entrySign = (e: Pick<SalaryEntry, 'kind'>) => (e.kind === 'bonus' ? 1 : -1)

/** Сумма начислений за занятия. */
export const accrualsTotal = (accruals: SalaryAccrual[]) => sumMoney(accruals.map(a => a.amount))
