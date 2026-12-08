/* «Баланс и счета» кабинета центра. Ответ сервера — backend/internal/modules/billing/settlement.go. */
import type { InvoiceDto } from '@/features/billing/api/types'
import type { TopUpRequestDto } from '@/features/finance/api/types'

/** Проводка по балансу на платформе: пополнение, списание или сторно пополнения. Записи неизменяемы (BR-010). */
export interface SettlementLedgerItem {
  at: string
  type: 'topup' | 'charge' | 'storno'
  /** > 0 — пополнение, < 0 — списание или сторно. */
  amount: number
  balanceAfter: number
  comment: string
}

/** GET /centers/{id}/settlement — доступен владельцу своего центра и SuperAdmin. */
export interface Settlement {
  balance: number
  /** Сколько можно списать сейчас; считает сервер (овердрафт отключён — равно балансу). */
  available: number
  smsBalance: number
  /** Последние проводки, от новых к старым. */
  ledger: SettlementLedgerItem[]
  /** Открытые счета центра; fromBalance — можно ли оплатить с баланса. */
  invoices: InvoiceDto[]
  /** Запросы на пополнение, ещё не закрытые платформой. */
  topUpRequests: TopUpRequestDto[]
}
