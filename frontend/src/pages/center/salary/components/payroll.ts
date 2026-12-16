/* Ведомость к выплате за месяц (CTR-PAY-030): по каждому преподавателю — начислено по схемам, премии, авансы, штрафы, итог.
   Формула та же, что у сервера при отметке выплаты: итог = начислено + премии − авансы − штрафы. Сумму выплаты считает сервер,
   здесь итог — предпросмотр; после отметки показывается сумма из выплаты. */
import type { SalaryAccrual, SalaryEntry, SalaryPayout } from '../api/types'

export interface PayrollRow {
  teacherId: number
  accrued: number
  bonus: number
  advance: number
  fine: number
  net: number
  payout?: SalaryPayout
}

export function buildPayroll(accruals: SalaryAccrual[], entries: SalaryEntry[], payouts: SalaryPayout[]): PayrollRow[] {
  const rows = new Map<number, PayrollRow>()
  const row = (teacherId: number) => {
    let r = rows.get(teacherId)
    if (!r) {
      r = { teacherId, accrued: 0, bonus: 0, advance: 0, fine: 0, net: 0 }
      rows.set(teacherId, r)
    }
    return r
  }
  for (const a of accruals) row(a.teacherId).accrued += a.amount
  for (const e of entries) row(e.teacherId)[e.kind] += e.amount
  for (const p of payouts) row(p.teacherId).payout = p
  for (const r of rows.values()) r.net = r.accrued + r.bonus - r.advance - r.fine
  return [...rows.values()]
}

/** Знак записи в итоге: премия прибавляется, аванс и штраф вычитаются. */
export const entrySign = (kind: SalaryEntry['kind']) => (kind === 'bonus' ? 1 : -1)
