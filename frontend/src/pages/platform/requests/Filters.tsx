/* Чипы статуса заявки: на рассмотрении, одобрены, отклонены, все; «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { FilterChip } from '@/global/components/filters'
import { STATUSES, type RequestsFilters } from './use-requests-filters'

export function Filters({ filters: f }: { filters: RequestsFilters }) {
  const { t } = useTranslation()
  return (
    <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <div role="group" aria-label={t('requests.status')} className="flex flex-wrap gap-2">
        {STATUSES.map(s => (
          <FilterChip key={s} active={f.values.status === s} onClick={() => f.set('status', s)}>
            {t(`requests.statuses.${s}`)}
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
