/* Фильтр очереди в адресе: статус заявки (по умолчанию — на рассмотрении) и страница. */
import { PAGE_SIZE } from '@/lib/pager'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetConnectRequestsQuery } from './api/requestsApi'
import type { ConnectRequestsQuery } from './api/types'

export const STATUSES = ['pending', 'processed', 'declined', 'all'] as const

export function useRequestsFilters() {
  return useUrlFilters({ status: 'pending' }, { status: STATUSES })
}

export type RequestsFilters = ReturnType<typeof useRequestsFilters>

export function useConnectRequests(f: RequestsFilters) {
  return useGetConnectRequestsQuery({ status: f.values.status as ConnectRequestsQuery['status'], page: f.page, pageSize: PAGE_SIZE })
}
