/* «Начисления» (CTR-FIN-050, CTR-FIN-030, CTR-STU-010): месячные начисления на связку «ученик + группа» (BR-028).
   Ответ сервера — backend/internal/modules/cashier (charges.go, dto.go). Суммы — целые сомони. */

export interface Charge {
  id: number
  studentId: number
  studentName?: string
  groupId: number
  groupName?: string
  /** YYYY-MM */
  period: string
  base: number
  /** Ручная скидка центра отдельной строкой (CTR-FIN-100); total — уже со скидкой. */
  discount?: number
  total: number
  paid: number
  outstanding: number
  /** Просрочено — решает сервер. */
  overdue: boolean
  /** monthly — ежемесячное, manual — вручную, transfer — перенос долга. */
  source: string
  note: string
}

/** Строка свода должников (CTR-ANL-010): общий долг ученика, из него просрочено, число неоплаченных начислений. */
export interface Debtor {
  studentId: number
  studentName?: string
  outstanding: number
  overdue: number
  charges: number
}

export interface ChargeInput {
  studentId: number
  groupId: number
  period: string
  amount: number
  note: string
}
