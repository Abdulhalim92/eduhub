/* Панель фильтров реестра в одну строку: поиск, быстрые фильтры со счётчиками из «Требует внимания», тариф и город — кнопки с иконками. */
import { Layers, MapPin } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import type { CenterFilter } from './api/types'
import type { Attention } from '@/pages/platform/home/api/types'
import { useGetDictionariesQuery } from '@/features/dictionaries/api/dictionariesApi'
import { useGetAttentionQuery } from '@/pages/platform/home/api/homeApi'
import { PAGE_SIZE } from '@/lib/pager'
import { useGetCentersQuery } from './api/centersApi'
import { IconFilter, SearchInput, SegmentedFilter } from '@/global/components/filters'
import { CENTER_FILTERS, type useCentersFilters } from './use-centers-filters'

/** Счётчик быстрого фильтра из сводки сервера (у «Все» — всего центров на платформе, из реестра). */
const CHIP_COUNT: Record<Exclude<CenterFilter, 'all'>, (a: Attention) => number> = {
  overdraft: a => a.overdraft,
  expiring: a => a.expiring,
  churn: a => a.churn,
  blocked: a => a.blocked,
}

export function Filters({ state }: { state: ReturnType<typeof useCentersFilters> }) {
  const { t } = useTranslation()
  const { filters, setFilter, isFiltered, reset } = state
  const dict = useGetDictionariesQuery().data
  const attention = useGetAttentionQuery().data
  // тот же запрос, что у таблицы (те же параметры) — RTK Query отправляет его один раз
  const { q, plan, city, filter, page } = filters
  const platformTotal = useGetCentersQuery({ q, plan, city, filter, page, pageSize: PAGE_SIZE }).data?.platformTotal
  const count = (f: CenterFilter) => (f === 'all' ? (platformTotal ?? null) : attention ? CHIP_COUNT[f](attention) : null)

  return (
    <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <SearchInput value={filters.q} onChange={v => setFilter('q', v)} label={t('centers.filters.search')} placeholder={t('centers.filters.searchPlaceholder')} />
      <SegmentedFilter
        label={t('centers.filters.quick')}
        value={filters.filter}
        onChange={v => setFilter('filter', v)}
        options={CENTER_FILTERS.map(f => ({ value: f, label: t(`centers.filters.chips.${f}`), count: count(f) }))}
      />
      <div className="ml-auto flex items-center gap-2">
        {isFiltered && (
          <button type="button" onClick={reset} className="mr-1 text-xs font-semibold text-brand hover:underline">
            {t('common.resetFilters')}
          </button>
        )}
        <IconFilter
          icon={Layers}
          label={t('centers.filters.plan')}
          allLabel={t('centers.filters.allPlans')}
          value={filters.plan}
          options={dict?.plans.map(p => ({ value: p.name, label: p.name })) ?? []}
          onChange={v => setFilter('plan', v)}
        />
        <IconFilter
          icon={MapPin}
          label={t('centers.filters.city')}
          allLabel={t('centers.filters.allCities')}
          value={filters.city}
          options={dict?.cities.map(c => ({ value: c, label: c })) ?? []}
          onChange={v => setFilter('city', v)}
        />
      </div>
    </div>
  )
}
