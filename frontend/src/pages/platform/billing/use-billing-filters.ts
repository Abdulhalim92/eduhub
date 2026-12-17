/* Фильтры реестра счетов в адресе: вкладка статуса, тип счёта, поиск, страница. Список приходит целиком, страницы по 10 — на клиенте. */
import { PAGE_SIZE } from '@/lib/pager'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetInvoicesQuery } from './api/invoicesApi'
import type { InvoiceTab, InvoicesQuery } from './api/types'

export const TABS = ['all', 'pending', 'overdue', 'paid', 'cancelled'] as const satisfies readonly InvoiceTab[]
export const KINDS = ['all', 'renewal', 'plan_change', 'course'] as const

export function useBillingFilters() {
  return useUrlFilters({ status: 'all', kind: 'all', q: '' }, { status: TABS, kind: KINDS })
}

export type BillingFilters = ReturnType<typeof useBillingFilters>

/** Один запрос на набор фильтров — общий для плиток, вкладок и таблицы. */
export function useInvoices(f: BillingFilters) {
  const query = useGetInvoicesQuery(f.values as unknown as InvoicesQuery)
  return { query, page: paginate(query.data?.items ?? [], f.page, PAGE_SIZE) }
}
