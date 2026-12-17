/* Фильтры: окно (чипы), тариф (из центров окна), счёт; «Сбросить фильтры». */
import { useMemo } from 'react'
import { useTranslation } from 'react-i18next'
import { FilterChip, FilterSelect } from '@/global/components/filters'
import { useExpiringList, WINDOWS, type ExpiringFilters } from './use-expiring-filters'

export function Filters({ filters: f }: { filters: ExpiringFilters }) {
  const { t } = useTranslation()
  const { days, plan, inv } = f.values
  const data = useExpiringList(f).query.data
  const plans = useMemo(() => [...new Set((data?.items ?? []).map(c => c.plan))], [data])

  return (
    <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <div className="flex flex-wrap items-center gap-2" role="group" aria-label={t('expiring.window')}>
        {WINDOWS.map(w => (
          <FilterChip key={w} active={days === w} onClick={() => f.set('days', w)}>
            {t('expiring.windowChip', { days: w })}
          </FilterChip>
        ))}
      </div>
      <FilterSelect label={t('expiring.plan')} value={plan} onChange={v => f.set('plan', v)}>
        <option value="all">{t('expiring.allPlans')}</option>
        {plans.map(p => (
          <option key={p} value={p}>
            {p}
          </option>
        ))}
        {/* тариф из ссылки, которого нет в окне, — показать выбранным, а не подменять */}
        {plan !== 'all' && !plans.includes(plan) && <option value={plan}>{plan}</option>}
      </FilterSelect>
      <FilterSelect label={t('expiring.invoice')} value={inv} onChange={v => f.set('inv', v)}>
        <option value="all">{t('expiring.invoiceAny')}</option>
        <option value="yes">{t('expiring.invoiceYes')}</option>
        <option value="no">{t('expiring.invoiceNo')}</option>
      </FilterSelect>
      {f.isFiltered() && (
        <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
          {t('common.resetFilters')}
        </button>
      )}
    </div>
  )
}
