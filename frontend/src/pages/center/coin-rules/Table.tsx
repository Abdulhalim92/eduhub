/* Правила: название, область, условие, награда, статус. Действия: изменить, включить или выключить. */
import { Power, SlidersHorizontal } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { isShowingPrevious } from '@/api/query-state'
import { FilterSelect } from '@/global/components/filters'
import { Pager } from '@/global/components/Pager'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatNumber } from '@/lib/format'
import { useUpdateCoinRuleMutation } from './api/coinRulesApi'
import type { CoinRule } from './api/types'
import { RuleDialog } from './components/RuleDialog'
import { useCoinRules, type CoinRulesFilters } from './use-coin-rules-filters'

export function Table({ filters: f }: { filters: CoinRulesFilters }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const query = useCoinRules(f)
  const data = query.data
  const [edit, setEdit] = useState<CoinRule | null>(null)
  const [update] = useUpdateCoinRuleMutation()

  const toggle = async (r: CoinRule) => {
    if (!center) return
    try {
      await update({ centerId: center.id, id: r.id, active: !r.active }).unwrap()
      toast.success(r.active ? t('coinRules.disabled', { name: r.name }) : t('coinRules.enabled', { name: r.name }))
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  const columns: Column<CoinRule>[] = [
    { key: 'name', header: t('coinRules.columns.name'), card: 'title', cell: r => <span className="font-semibold text-heading">{r.name}</span> },
    { key: 'scope', header: t('coinRules.columns.scope'), cell: r => r.scopeLabel },
    { key: 'condition', header: t('coinRules.columns.condition'), cell: r => r.condition },
    { key: 'coin', header: t('coinRules.columns.coin'), align: 'right', cell: r => <span className="tabular-nums">{formatNumber(r.coin)}</span> },
    { key: 'status', header: t('coinRules.columns.status'), cell: r => <StatusBadge tone={r.active ? 'emerald' : 'slate'}>{r.active ? t('coinRules.active') : t('coinRules.inactive')}</StatusBadge> },
  ]

  return (
    <>
      <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
        <FilterSelect label={t('coinRules.columns.scope')} value={f.values.scope} onChange={v => f.set('scope', v)}>
          <option value="">{t('groups.filters.all')}</option>
          {Object.entries(data?.scopes ?? {}).map(([value, label]) => (
            <option key={value} value={value}>
              {label}
            </option>
          ))}
        </FilterSelect>
        {f.isFiltered() && (
          <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
            {t('common.resetFilters')}
          </button>
        )}
      </div>
      <div className="flex-1">
        <DataTable
          data={data?.items}
          columns={columns}
          rowKey={r => r.id}
          rowLabel={r => r.name}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: f.isFiltered() ? t('coinRules.emptyFiltered') : t('coinRules.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          actions={
            center?.status === 'active'
              ? r => [
                  { label: t('coinRules.menu.edit'), icon: SlidersHorizontal, onSelect: () => setEdit(r) },
                  { label: r.active ? t('coinRules.menu.disable') : t('coinRules.menu.enable'), icon: Power, onSelect: () => toggle(r) },
                ]
              : undefined
          }
          refreshing={isShowingPrevious(query)}
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
      {center && data && <RuleDialog open={!!edit} centerId={center.id} scopes={data.scopes} rule={edit ?? undefined} onClose={() => setEdit(null)} />}
    </>
  )
}
