/* Плитки: в зоне риска (доля от активных), высокий риск, выручка под угрозой, без менеджера. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import { formatMoney, formatNumber } from '@/lib/format'
import { useChurnList, type ChurnFilters } from '../use-churn-filters'

export function Tiles({ filters }: { filters: ChurnFilters }) {
  const { t } = useTranslation()
  const meta = useChurnList(filters).query.data?.meta
  const to = (q: Record<string, string>) => `/platform/churn?${new URLSearchParams(q)}`
  if (!meta)
    return (
      <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
        {Array.from({ length: 4 }, (_, i) => (
          <div key={i} className="h-28 animate-pulse rounded-2xl bg-slate-100" />
        ))}
      </div>
    )
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      <StatTile
        label={t('churn.tiles.total')}
        value={formatNumber(meta.total)}
        sub={t('churn.tiles.totalSub', { pct: meta.activeCenters ? Math.round((meta.total / meta.activeCenters) * 100) : 0 })}
        valueClassName={meta.total ? 'text-amber-600' : undefined}
      />
      <StatTile to={to({ risk: 'high' })} label={t('churn.tiles.high')} value={formatNumber(meta.high)} sub={t('churn.tiles.highSub')} valueClassName={meta.high ? 'text-rose-600' : undefined} />
      <StatTile label={t('churn.tiles.mrr')} value={formatMoney(meta.mrrAtRisk)} sub={t('churn.tiles.mrrSub')} />
      <StatTile
        to={to({ filter: 'nomanager' })}
        label={t('churn.tiles.noManager')}
        value={formatNumber(meta.withoutManager)}
        sub={meta.withoutManager ? t('churn.tiles.noManagerSub') : t('churn.tiles.allAssigned')}
        valueClassName={meta.withoutManager ? 'text-rose-600' : undefined}
      />
    </div>
  )
}
