import type { InvoiceDto } from '@/features/billing/api/types'
import type { UsageItem } from '@/features/centers/api/types'

/** Краткие данные центра в ответах смены тарифа. Использование лимитов, цена тарифа и баланс — в CenterDto экрана. */
export interface PlanCenterBrief {
  id: number
  name: string
  city: string
  owner: string
  phone: string
  plan: string
}

/** Тариф-кандидат при смене тарифа центра (PLT-TRF-020). */
export interface PlanOption {
  id: string
  name: string
  price: number
  /** Разница в цене с текущим тарифом, сомони/мес. */
  delta: number
  /** Лимиты, которые центр превысит, готовым текстом («сотрудники 7 > 5»). Такой тариф выбрать можно: сверх лимита приостанавливается (BR-008, BR-044). */
  exceeded: string[] | null
  fits: boolean
  /** Хватает баланса, чтобы сразу списать оплату (BR-005, овердрафт отключён). */
  payable: boolean
  recommended: boolean
  /** Использование лимитов центра на этом тарифе. */
  after?: UsageItem[]
  /** Баланс на платформе после списания цены этого тарифа. */
  balanceAfter?: number
}

/** Запись истории смен тарифа центра (из журнала аудита). */
export interface PlanHistoryItem {
  at: string
  from: string
  to: string
  reason: string
  /** Запланированное понижение: вступит в конце оплаченного периода. */
  scheduled: boolean
}

/** GET /centers/{id}/plan-change */
export interface PlanChangeInfo {
  center: PlanCenterBrief
  options: PlanOption[]
  /** Открытый счёт на смену тарифа (BR-007: один на центр); пока он есть, новую смену начать нельзя. */
  pending: InvoiceDto | null
  history?: PlanHistoryItem[]
}

export interface PlanChangePayload {
  planId: string
  reason: string
  /** Сразу списать с баланса на платформе. */
  payFromBalance?: boolean
  /** Сменить сейчас, оплата позже (решение SuperAdmin, PLT-TRF-030); нужно deferConfirmed. */
  deferPayment?: boolean
  deferConfirmed?: boolean
  /** Тариф меньше использования центра: SuperAdmin подтвердил приостановку сверх лимита (BR-008, BR-044). */
  acceptSuspension?: boolean
}

/** invoice — выставлен счёт (тариф сменится после оплаты, BR-001); paid — списано с баланса и применено; deferred — применено с отсрочкой; applied — бесплатный тариф. */
export interface PlanChangeResult {
  mode: 'invoice' | 'paid' | 'deferred' | 'applied'
  center: PlanCenterBrief
  invoice: InvoiceDto | null
}
