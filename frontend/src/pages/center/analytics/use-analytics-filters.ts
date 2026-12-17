/* Фильтры рейтинга в адресе: группа, поиск, диапазон баллов, страница. Страницы — на сервере. */
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { PAGE_SIZE } from '@/lib/pager'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetAnalyticsQuery } from './api/analyticsApi'

export function useAnalyticsFilters() {
  return useUrlFilters({ groupId: '', q: '', coinFrom: '', coinTo: '' })
}

export type AnalyticsFilters = ReturnType<typeof useAnalyticsFilters>

export function useAnalytics(f: AnalyticsFilters) {
  const { center } = useCabinet()
  return useGetAnalyticsQuery({ centerId: center?.id ?? 0, ...f.values, page: f.page, pageSize: PAGE_SIZE }, { skip: !center })
}
