/* Фильтры: роль (переключатель со счётчиками), поиск по имени и телефону, «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { SearchInput, SegmentedFilter } from '@/global/components/filters'
import { useStaff, type StaffFilters } from './use-staff-filters'

export function Filters({ filters: f }: { filters: StaffFilters }) {
  const { t } = useTranslation()
  const data = useStaff(f).data
  return (
    <div className="flex flex-col gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <SearchInput value={f.values.q} onChange={q => f.set('q', q)} placeholder={t('users.searchPlaceholder')} label={t('staff.search')} />
      <div className="flex flex-wrap items-center gap-3">
        <SegmentedFilter
          label={t('staff.role')}
          value={f.values.role}
          options={[{ value: '', label: t('staff.allRoles') }, ...Object.entries(data?.roles ?? {}).map(([k, label]) => ({ value: k, label, count: data?.counts[k] ?? 0 }))]}
          onChange={v => f.set('role', v)}
        />
        {f.isFiltered() && (
          <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
            {t('common.resetFilters')}
          </button>
        )}
      </div>
    </div>
  )
}
