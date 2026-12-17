/* Фильтры «Истекающих подписок» в адресе: окно 7/14/30 дней, тариф, счёт (выставлен / нет), страница.
   Окно уходит на сервер; тариф и счёт фильтруют уже полученный список (он небольшой). */
import { useGetExpiringQuery } from './api/expiringApi'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { PAGE_SIZE } from '@/lib/pager'

export const WINDOWS = ['7', '14', '30'] as const
const INVOICE = ['all', 'yes', 'no'] as const

export function useExpiringFilters() {
  return useUrlFilters({ days: '14', plan: 'all', inv: 'all' }, { days: WINDOWS, inv: INVOICE })
}

export type ExpiringFilters = ReturnType<typeof useExpiringFilters>

/** Список окна, отфильтрованный по тарифу и счёту, и текущая страница. Один запрос на окно — общий для всех блоков страницы. */
export function useExpiringList(f: ExpiringFilters) {
  const { days, plan, inv } = f.values
  const query = useGetExpiringQuery(Number(days))
  const items = query.data?.items ?? []
  const filtered = items.filter(c => (plan === 'all' || c.plan === plan) && (inv === 'all' || (inv === 'yes' ? !!c.invoice : !c.invoice)))
  return { query, filtered, page: paginate(filtered, f.page, PAGE_SIZE) }
}
