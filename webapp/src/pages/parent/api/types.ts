/* Кабинет родителя (LRN-PRN-010…030): GET /me/children — дети, связанные с родителем опекой (backend/internal/modules/parent).
   Данные по ребёнку (расписание, баллы, деньги) — в тех же форматах, что у ученика: pages/learner/types.ts. */

/** Ребёнок родителя. status — active или blocked; group — null, если ребёнок не в группе. */
export interface Child {
  studentId: number
  name: string
  status: 'active' | 'blocked' | string
  centerId: number
  centerName: string
  group: { id: number; name: string; course: string } | null
  /** У центра ребёнка подключён эквайринг: начисление можно оплатить картой (CTR-FIN-060). */
  onlinePay: boolean
}

/** Намерение онлайн-оплаты (CTR-FIN-060): created — ждёт оплаты у провайдера (живёт 60 минут), paid — платёж записан,
    failed — провайдер отказал, expired — срок истёк или по начислению создано новое намерение. */
export type IntentStatus = 'created' | 'paid' | 'failed' | 'expired'
export interface PaymentIntent {
  id: number
  chargeId: number
  amount: number
  orderRef: string
  status: IntentStatus | string
  /** Страница оплаты провайдера; пусто — провайдер без страницы. */
  redirectUrl: string
  paymentId: number | null
  createdAt: string
  paidAt: string | null
  expiresAt: string | null
}

/** Заявка о переводе (CTR-FIN-065, BR-053): pending — ждёт подтверждения центром, confirmed — создан платёж,
    rejected — отклонена с причиной, withdrawn — отозвана родителем. */
export type TransferStatus = 'pending' | 'confirmed' | 'rejected' | 'withdrawn'
export interface TransferRequest {
  id: number
  studentId: number
  groupId: number
  groupName?: string
  /** YYYY-MM */
  period: string
  amount: number
  txNo: string
  cardLast4: string
  /** YYYY-MM-DD */
  transferredOn: string
  status: TransferStatus | string
  reason: string
  paymentId: number | null
  decidedAt: string | null
  createdAt: string
}
export interface TransferPage {
  items: TransferRequest[]
  total: number
  page: number
  pageSize: number
}
export interface CreateTransfer {
  groupId: number
  period: string
  amount: number
  txNo: string
  cardLast4: string
  transferredOn: string
}
