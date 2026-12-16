/* Фильтры расписания: филиал, преподаватель, «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { FilterSelect } from '@/global/components/filters'
import { useSchedule, type ScheduleFilters } from './use-schedule-filters'

export function Filters({ filters: f }: { filters: ScheduleFilters }) {
  const { t } = useTranslation()
  const o = useSchedule(f).data?.options
  return (
    <div className="flex flex-wrap items-center gap-3">
      <FilterSelect label={t('groups.filters.branch')} value={f.values.branch} onChange={v => f.set('branch', v)}>
        <option value="">{t('groups.filters.all')}</option>
        {o?.branches.map(b => (
          <option key={b} value={b}>
            {b}
          </option>
        ))}
      </FilterSelect>
      <FilterSelect label={t('groups.filters.teacher')} value={f.values.teacherId} onChange={v => f.set('teacherId', v)}>
        <option value="">{t('groups.filters.all')}</option>
        {o?.teachers.map(x => (
          <option key={x.id} value={x.id}>
            {x.name}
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
