/* Фильтры: роль, филиал, поиск по имени и телефону, «Сбросить фильтры». */
import { useTranslation } from 'react-i18next'
import { FilterSelect, SearchInput } from '@/components/filters'
import { useUsers, type UsersFilters } from './use-users-filters'

export function Filters({ filters: f }: { filters: UsersFilters }) {
  const { t } = useTranslation()
  const data = useUsers(f).data
  return (
    <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <SearchInput value={f.values.q} onChange={q => f.set('q', q)} placeholder={t('users.searchPlaceholder')} label={t('users.search')} />
      <FilterSelect label={t('users.role')} value={f.values.role} onChange={v => f.set('role', v)}>
        <option value="">{t('users.allRoles')}</option>
        {Object.entries(data?.roles ?? {}).map(([value, label]) => (
          <option key={value} value={value}>
            {label}
          </option>
        ))}
      </FilterSelect>
      <FilterSelect label={t('users.branch')} value={f.values.branch} onChange={v => f.set('branch', v)}>
        <option value="">{t('users.allBranches')}</option>
        {(data?.branches ?? []).map(b => (
          <option key={b} value={b}>
            {b}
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
