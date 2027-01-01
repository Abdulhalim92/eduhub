/* Долг по начислениям: сумма остатков, число неоплаченных месяцев, есть ли просрочка. */
import { sumMoney } from '@/lib/money'
import type { Charge } from '../types'

export function debtOf(charges: Charge[]) {
  const due = charges.filter(c => c.outstanding > 0)
  // сумма — в дирамах: 0,1 + 0,2 не превращается в 0,30000000000000004
  return { amount: sumMoney(due.map(c => c.outstanding)), months: due.length, overdue: due.some(c => c.overdue) }
}

/** Статус месяца для метки: оплачен, к оплате или просрочен. */
export const chargeStatus = (c: Charge) =>
  c.outstanding <= 0
    ? ({ key: 'student.finance.statusPaid', tone: 'emerald' } as const)
    : c.overdue
      ? ({ key: 'student.finance.statusOverdue', tone: 'rose' } as const)
      : ({ key: 'student.finance.statusDue', tone: 'amber' } as const)
