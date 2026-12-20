/* Долг по начислениям: сумма остатков, число неоплаченных месяцев, есть ли просрочка. */
import type { Charge } from '../api/types'

export function debtOf(charges: Charge[]) {
  const due = charges.filter(c => c.outstanding > 0)
  return { amount: due.reduce((s, c) => s + c.outstanding, 0), months: due.length, overdue: due.some(c => c.overdue) }
}

/** Статус месяца для метки: оплачен, к оплате или просрочен. */
export const chargeStatus = (c: Charge) =>
  c.outstanding <= 0
    ? ({ key: 'student.finance.statusPaid', tone: 'emerald' } as const)
    : c.overdue
      ? ({ key: 'student.finance.statusOverdue', tone: 'rose' } as const)
      : ({ key: 'student.finance.statusDue', tone: 'amber' } as const)
