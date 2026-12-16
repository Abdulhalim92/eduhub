/* Вкладки статуса со счётчиками, поиск, тип счёта, «Сбросить фильтры». Счётчики считаются внутри выбранного типа и поиска. */
import { useTranslation } from 'react-i18next'
import { FilterChip, FilterSelect, SearchInput } from '@/global/components/filters'
import { KINDS, TABS, useInvoices, type BillingFilters } from './use-billing-filters'

export function Filters({ filters: f }: { filters: BillingFilters }) {
  const { t } = useTranslation()
  const m = useInvoices(f).query.data?.summary
  const count = (tab: (typeof TABS)[number]) => (!m ? null : tab === 'all' ? m.total : m.counts[tab])
  return (
    <div className="flex flex-col gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <div className="flex flex-wrap items-center gap-2" role="group" aria-label={t('invoices.tabsLabel')}>
        {TABS.map(tab => {
          const n = count(tab)
          const label = t(`invoices.tabs.${tab}`)
          return (
            <FilterChip key={tab} active={f.values.status === tab} onClick={() => f.set('status', tab)}>
              {n === null ? label : t('invoices.tabCount', { label, count: n })}
            </FilterChip>
          )
        })}
      </div>
      <div className="flex flex-wrap items-center gap-3">
        <SearchInput value={f.values.q} onChange={q => f.set('q', q)} placeholder={t('invoices.searchPlaceholder')} label={t('invoices.search')} />
        <FilterSelect label={t('invoices.kind')} value={f.values.kind} onChange={v => f.set('kind', v)}>
          {KINDS.map(k => (
            <option key={k} value={k}>
              {t(`invoices.kinds.${k}`)}
            </option>
          ))}
        </FilterSelect>
        {f.isFiltered() && (
          <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
            {t('common.resetFilters')}
          </button>
        )}
      </div>
    </div>
  )
}
