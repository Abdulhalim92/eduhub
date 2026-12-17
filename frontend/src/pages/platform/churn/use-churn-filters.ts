/* Фильтры «Риска оттока» в адресе: быстрый фильтр (уходит на сервер), уровень риска (фильтрует полученный список), страница. */
import type { RiskLevel } from '@/features/centers/api/types'
import { PAGE_SIZE } from '@/lib/pager'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetChurnQuery } from './api/churnApi'
import type { ChurnFilter } from './api/types'

export const CHIPS = ['all', 'nomanager', 'contacted'] as const satisfies readonly ChurnFilter[]
export const LEVELS = ['high', 'medium', 'low'] as const satisfies readonly RiskLevel[]

export function useChurnFilters() {
  return useUrlFilters({ filter: 'all', risk: 'all' }, { filter: CHIPS, risk: ['all', ...LEVELS] })
}

export type ChurnFilters = ReturnType<typeof useChurnFilters>

/** Список по быстрому фильтру, отфильтрованный по уровню риска, и текущая страница. Один запрос — общий для всех блоков страницы. */
export function useChurnList(f: ChurnFilters) {
  const query = useGetChurnQuery(f.values.filter as ChurnFilter)
  const risk = f.values.risk
  const filtered = (query.data?.items ?? []).filter(c => risk === 'all' || c.riskLevel === risk)
  return { query, filtered, page: paginate(filtered, f.page, PAGE_SIZE) }
}
