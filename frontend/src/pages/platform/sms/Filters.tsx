/* Фильтры истории продаж: поиск по центру или номеру, пакет, статус со счётчиками, «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { FilterChip, FilterSelect, SearchInput } from '@/global/components/filters'
import { formatNumber } from '@/lib/format'
import { useGetSmsCatalogQuery } from './api/smsBillingApi'
import { STATUSES, useSales, type SmsFilters } from './use-sms-filters'

export function Filters({ filters: f }: { filters: SmsFilters }) {
  const { t } = useTranslation()
  const packages = useGetSmsCatalogQuery().data?.packages ?? []
  const counts = useSales(f).data?.counts
  return (
    <div className="flex flex-col gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <div className="flex flex-wrap items-center gap-3">
        <SearchInput value={f.values.q} onChange={q => f.set('q', q)} placeholder={t('smsBilling.searchPlaceholder')} label={t('smsBilling.search')} />
        <FilterSelect label={t('smsBilling.package')} value={f.values.packageId} onChange={v => f.set('packageId', v)}>
          <option value="all">{t('smsBilling.allPackages')}</option>
          {packages.map(p => (
            <option key={p.id} value={p.id}>
              {t('smsBilling.packageName', { value: formatNumber(p.sms) })}
            </option>
          ))}
        </FilterSelect>
      </div>
      <div className="flex flex-wrap items-center gap-2" role="group" aria-label={t('smsBilling.statusLabel')}>
        {STATUSES.map(s => {
          const label = t(`smsBilling.statuses.${s}`)
          const n = s === 'all' || !counts ? null : counts[s]
          return (
            <FilterChip key={s} active={f.values.status === s} onClick={() => f.set('status', s)}>
              {n === null ? label : t('smsBilling.statusCount', { label, count: n })}
            </FilterChip>
          )
        })}
        {f.isFiltered() && (
          <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
            {t('common.resetFilters')}
          </button>
        )}
      </div>
    </div>
  )
}
