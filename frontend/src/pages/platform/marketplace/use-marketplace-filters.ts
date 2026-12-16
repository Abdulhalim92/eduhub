/* Фильтры каталога в адресе: поиск, направление, статус, страница (9 карточек, PLT-MKT-010). Смена фильтра — на первую страницу. */
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetCoursesQuery } from './api/marketplaceApi'
import type { CoursesQuery } from './api/types'

export const PAGE = 9
export const STATUSES = ['all', 'published', 'draft'] as const

export function useMarketplaceFilters() {
  return useUrlFilters({ q: '', direction: 'all', status: 'all' }, { status: STATUSES })
}

export type MarketplaceFilters = ReturnType<typeof useMarketplaceFilters>

/** Один запрос на набор фильтров — общий для плиток, фильтров и сетки. */
export function useCourses(f: MarketplaceFilters) {
  const query = useGetCoursesQuery(f.values as CoursesQuery)
  return { query, page: paginate(query.data?.items ?? [], f.page, PAGE) }
}
