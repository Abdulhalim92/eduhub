/* Фильтры: курс, филиал, преподаватель, статус, «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { FilterSelect } from '@/global/components/filters'
import { useGroups, type GroupsFilters } from './use-groups-filters'

export function Filters({ filters: f }: { filters: GroupsFilters }) {
  const { t } = useTranslation()
  const o = useGroups(f).data?.options
  const all = <option value="">{t('groups.filters.all')}</option>
  return (
    <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <FilterSelect label={t('groups.filters.course')} value={f.values.course} onChange={v => f.set('course', v)}>
        {all}
        {o?.courses.map(c => (
          <option key={c} value={c}>
            {c}
          </option>
        ))}
      </FilterSelect>
      <FilterSelect label={t('groups.filters.branch')} value={f.values.branch} onChange={v => f.set('branch', v)}>
        {all}
        {o?.branches.map(b => (
          <option key={b} value={b}>
            {b}
          </option>
        ))}
      </FilterSelect>
      <FilterSelect label={t('groups.filters.teacher')} value={f.values.teacherId} onChange={v => f.set('teacherId', v)}>
        {all}
        {o?.teachers.map(x => (
          <option key={x.id} value={x.id}>
            {x.name}
          </option>
        ))}
      </FilterSelect>
      <FilterSelect label={t('groups.filters.status')} value={f.values.status} onChange={v => f.set('status', v)}>
        {all}
        <option value="active">{t('groups.status.active')}</option>
        <option value="archived">{t('groups.status.archived')}</option>
      </FilterSelect>
      {f.isFiltered() && (
        <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
          {t('common.resetFilters')}
        </button>
      )}
    </div>
  )
}
