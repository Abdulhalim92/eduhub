/* Поиск по центру, сотруднику и причине; действие, тип объекта, период; «Сбросить фильтры» (PLT-AUD-020). */
import { useTranslation } from 'react-i18next'
import { FilterSelect, SearchInput } from '@/global/components/filters'
import { actionLabel } from './components/labels'
import { ENTITY_TYPES, PERIODS, useAudit, type AuditFilters } from './use-audit-filters'

export function Filters({ filters: f }: { filters: AuditFilters }) {
  const { t } = useTranslation()
  const actions = useAudit(f).data?.actions ?? []
  return (
    <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
      <SearchInput value={f.values.q} onChange={q => f.set('q', q)} placeholder={t('audit.searchPlaceholder')} label={t('audit.search')} />
      <FilterSelect label={t('audit.action')} value={f.values.action} onChange={v => f.set('action', v)}>
        <option value="">{t('audit.allActions')}</option>
        {[...new Set([f.values.action, ...actions])].filter(Boolean).map(a => (
          <option key={a} value={a}>
            {actionLabel(t, a)}
          </option>
        ))}
      </FilterSelect>
      <FilterSelect label={t('audit.entity')} value={f.values.entityType} onChange={v => f.set('entityType', v)}>
        {ENTITY_TYPES.map(e => (
          <option key={e} value={e}>
            {t(`audit.entities.${e || 'all'}`)}
          </option>
        ))}
      </FilterSelect>
      <FilterSelect label={t('audit.period')} value={f.values.days} onChange={v => f.set('days', v)}>
        {PERIODS.map(p => (
          <option key={p} value={p}>
            {t(`audit.periods.d${p}`)}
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
