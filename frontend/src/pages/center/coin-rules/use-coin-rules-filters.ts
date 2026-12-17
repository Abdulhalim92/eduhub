/* Фильтр правил в адресе: область, страница. */
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { PAGE_SIZE } from '@/lib/pager'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetCoinRulesQuery } from './api/coinRulesApi'

export function useCoinRulesFilters() {
  return useUrlFilters({ scope: '' })
}

export type CoinRulesFilters = ReturnType<typeof useCoinRulesFilters>

export function useCoinRules(f: CoinRulesFilters) {
  const { center } = useCabinet()
  return useGetCoinRulesQuery({ centerId: center?.id ?? 0, scope: f.values.scope, page: f.page, pageSize: PAGE_SIZE }, { skip: !center })
}
