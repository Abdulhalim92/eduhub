/* Фильтры: поиск по имени, группа, баллы «от — до», «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { FilterSelect, SearchInput } from '@/global/components/filters'
import { useAnalytics, type AnalyticsFilters } from './use-analytics-filters'

export function Filters({ filters: f }: { filters: AnalyticsFilters }) {
  const { t } = useTranslation()
  const groups = useAnalytics(f).data?.groups ?? []
  const range = (key: 'coinFrom' | 'coinTo', label: string) => (
    <input
      type="number"
      min={0}
      inputMode="numeric"
      aria-label={label}
      placeholder={label}
      value={f.values[key]}
      onChange={e => f.set(key, e.target.value)}
      className="w-20 bg-transparent py-1 font-semibold text-slate-800 focus:outline-none"
    />
  )
  return (
    <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <SearchInput value={f.values.q} onChange={q => f.set('q', q)} placeholder={t('analytics.searchPlaceholder')} label={t('analytics.search')} />
      <FilterSelect label={t('analytics.group')} value={f.values.groupId} onChange={v => f.set('groupId', v)}>
        <option value="">{t('groups.filters.all')}</option>
        {groups.map(g => (
          <option key={g.id} value={g.id}>
            {g.name}
          </option>
        ))}
      </FilterSelect>
      <div className="flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-3 py-1 text-xs text-slate-500" role="group" aria-label={t('analytics.coinRange')}>
        {t('analytics.coin')}
        {range('coinFrom', t('analytics.from'))}—{range('coinTo', t('analytics.to'))}
      </div>
      {f.isFiltered() && (
        <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
          {t('common.resetFilters')}
        </button>
      )}
    </div>
  )
}
