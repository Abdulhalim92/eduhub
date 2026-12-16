/* Фильтры каталога: поиск по названию, направление, статус, «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { FilterChip, FilterSelect, SearchInput } from '@/global/components/filters'
import { STATUSES, useCourses, type MarketplaceFilters } from './use-marketplace-filters'

export function Filters({ filters: f }: { filters: MarketplaceFilters }) {
  const { t } = useTranslation()
  const directions = useCourses(f).query.data?.directions ?? []
  return (
    <div className="flex flex-wrap items-center gap-3">
      <SearchInput value={f.values.q} onChange={q => f.set('q', q)} placeholder={t('marketplace.searchPlaceholder')} label={t('marketplace.search')} />
      <FilterSelect label={t('marketplace.direction')} value={f.values.direction} onChange={v => f.set('direction', v)}>
        <option value="all">{t('marketplace.allDirections')}</option>
        {directions.map(d => (
          <option key={d} value={d}>
            {d}
          </option>
        ))}
      </FilterSelect>
      <div className="flex flex-wrap items-center gap-2" role="group" aria-label={t('marketplace.statusLabel')}>
        {STATUSES.map(s => (
          <FilterChip key={s} active={f.values.status === s} onClick={() => f.set('status', s)}>
            {t(`marketplace.statuses.${s}`)}
          </FilterChip>
        ))}
      </div>
      {f.isFiltered() && (
        <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
          {t('common.resetFilters')}
        </button>
      )}
    </div>
  )
}
