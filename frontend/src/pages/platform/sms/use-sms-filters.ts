/* Фильтры истории продаж в адресе: поиск, пакет, статус, страница. Страницы — на сервере. */
import { PAGE_SIZE } from '@/lib/pager'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetSmsSalesQuery } from './api/smsBillingApi'
import type { SaleStatus } from './api/types'

export const STATUSES = ['all', 'paid', 'bonus', 'low'] as const satisfies readonly SaleStatus[]

export function useSmsFilters() {
  return useUrlFilters({ q: '', status: 'all', packageId: 'all' }, { status: STATUSES })
}

export type SmsFilters = ReturnType<typeof useSmsFilters>

export function useSales(f: SmsFilters) {
  const { q, status, packageId } = f.values
  return useGetSmsSalesQuery({ q, status: status as SaleStatus, packageId, page: f.page, pageSize: PAGE_SIZE })
}
