/* Быстрые фильтры со счётчиками (Все / Без менеджера / Связались) и уровень риска; «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { FilterSelect, SegmentedFilter } from '@/global/components/filters'
import { CHIPS, LEVELS, useChurnList, type ChurnFilters } from './use-churn-filters'

export function Filters({ filters: f }: { filters: ChurnFilters }) {
  const { t } = useTranslation()
  const meta = useChurnList(f).query.data?.meta
  const count = (chip: (typeof CHIPS)[number]) => (!meta ? null : chip === 'all' ? meta.total : chip === 'nomanager' ? meta.withoutManager : meta.contacted)
  return (
    <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <SegmentedFilter
        label={t('churn.quick')}
        value={f.values.filter}
        onChange={v => f.set('filter', v)}
        options={CHIPS.map(chip => ({ value: chip, label: t(`churn.chips.${chip}`), count: count(chip) }))}
      />
      <FilterSelect label={t('churn.risk')} value={f.values.risk} onChange={v => f.set('risk', v)}>
        <option value="all">{t('churn.riskAny')}</option>
        {LEVELS.map(l => (
          <option key={l} value={l}>
            {t(`churn.levels.${l}`)}
          </option>
        ))}
      </FilterSelect>
      {f.isFiltered() && (
        <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
          {t('common.resetFilters')}
        </button>
      )}
    </div>
  )
}
