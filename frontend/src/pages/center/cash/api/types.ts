/* «Касса» кабинета центра (CTR-FIN-020, 040, 060, 070, 090). Ответы сервера — backend/internal/modules/cashier/dto.go.
   Суммы — целые сомони. */

export type PayMethod = 'cash' | 'pos' | 'card' | 'p2p' | 'points'

/** Платёж ученика: paid — принят, refunded — возвращён; сверка — reconciledAt. */
export interface Payment {
  id: number
  receiptNo: string
  studentId: number
  studentName?: string
  groupId?: number
  groupName?: string
  purpose: string
  amount: number
  discountCoin: number
  discount: number
  final: number
  method: PayMethod
  lessons: number
  shiftId?: number
  status: 'paid' | 'refunded'
  refundReason?: string
  cashierName: string
  createdAt: string
  refundedAt?: string
  reconciledAt?: string
  /** Сверил тот же человек, что принял платёж (BR-040) — отмечается в отчёте. */
  selfReconciled: boolean
  txNo?: string
  cardLast4?: string
  paidAt?: string
  /** Переплата сверх начислений, сомони. */
  overpay?: number
}

export interface PaymentInput {
  studentId: number
  groupId: number | null
  purpose: string
  amount: number
  method: Exclude<PayMethod, 'points'>
  lessons: number
  discountCoin: number
  cashierName: string
  /** Месяц YYYY-MM, который покрывает платёж: с группой платёж распределяется на начисление (CTR-FIN-020); пусто — свободный платёж. */
  period?: string
  /** Только для p2p (BR-033): номер транзакции уникален в центре, последние 4 цифры карты, дата перевода. */
  txNo?: string
  cardLast4?: string
  p2pDate?: string
}

export interface Shift {
  id: number
  cashierName: string
  openedAt: string
  closedAt?: string
  status: 'open' | 'closed'
}

/** Z-отчёт закрытия смены. */
export interface ZReport {
  shift: Shift
  cash: number
  pos: number
  card: number
  gross: number
  refunds: number
  net: number
  payments: number
  refunded: number
}

/** Настройки кассы и баллов (CTR-SET-010): курс балла, максимальная скидка баллами, срок жизни баллов, порог крупного сторно. */
export interface CashSettings {
  coinRate: number
  maxDiscountPct: number
  coinTtlDays: number
  largeReversalSomoni: number
}
