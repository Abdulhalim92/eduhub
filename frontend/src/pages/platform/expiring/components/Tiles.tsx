/* Плитки окна: истекают за 7 дней, всего в окне, сумма продлений, выставлено счетов (и просрочки). */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import { formatMoney, formatNumber } from '@/lib/format'
import { useExpiringList, type ExpiringFilters } from '../use-expiring-filters'

export function Tiles({ filters }: { filters: ExpiringFilters }) {
  const { t } = useTranslation()
  // плитка-ссылка: тот же экран с нужным фильтром (остальные фильтры сбрасываются)
  const to = (q: Record<string, string>) => `/platform/expiring?${new URLSearchParams(q)}`
  const meta = useExpiringList(filters).query.data?.meta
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
        to={to({ days: '7' })}
        label={t('expiring.tiles.within7')}
        value={formatNumber(meta.within7)}
        sub={t('expiring.tiles.within7Sub')}
        valueClassName={meta.within7 ? 'text-rose-600' : undefined}
      />
      <StatTile label={t('expiring.tiles.count')} value={formatNumber(meta.count)} sub={t('expiring.tiles.countSub', { days: filters.values.days })} />
      <StatTile label={t('expiring.tiles.amount')} value={formatMoney(meta.amount)} sub={t('expiring.tiles.amountSub')} />
      <StatTile
        to={to({ days: filters.values.days, inv: 'no' })}
        label={t('expiring.tiles.invoiced')}
        value={t('expiring.tiles.invoicedValue', { invoiced: meta.invoiced, count: meta.count })}
        sub={meta.expired ? t('expiring.tiles.expired', { count: meta.expired }) : t('expiring.tiles.noExpired')}
        subClassName={meta.expired ? 'font-medium text-rose-600' : undefined}
      />
    </div>
  )
}
