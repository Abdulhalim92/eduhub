/* «B2B-биллинг и счета» (PLT-BIL-050): реестр счетов центрам. Ответ сервера — backend/internal/modules/billing (list.go). */
import type { InvoiceDto, InvoiceKind, InvoiceResponse } from '@/features/billing/api/types'

/** Вкладки реестра. «Просрочены» — открытые счета с истёкшим сроком (признак, не статус, BR-003). */
export type InvoiceTab = 'all' | 'pending' | 'overdue' | 'paid' | 'cancelled'

export interface InvoicesQuery {
  status: InvoiceTab
  kind: 'all' | InvoiceKind
  q: string
}

/** GET /billing/invoices — счётчики вкладок считаются внутри выбранного типа и поиска. */
export interface InvoicesListResponse {
  items: InvoiceResponse[]
  meta: {
    total: number
    pendingSum: number
    pendingCount: number
    overdueSum: number
    overdueCount: number
    /** Оплачено за 30 дней, сомони. */
    paid30: number
    counts: { pending: number; overdue: number; paid: number; cancelled: number }
  }
}

export interface InvoicesPage {
  items: InvoiceDto[]
  summary: InvoicesListResponse['meta']
}

/** POST /billing/invoices/remind — напоминание уходит только по ожидающим оплаты счетам, остальные пропускаются. */
export interface RemindResult {
  sent: number
  skipped: number
}
