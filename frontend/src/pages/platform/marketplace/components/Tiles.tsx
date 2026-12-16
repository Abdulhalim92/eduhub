/* Плитки каталога: опубликовано и черновиков, центров-покупателей, выручка, новые заявки центров. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import { formatMoney, formatNumber } from '@/lib/format'
import { useCourses, type MarketplaceFilters } from '../use-marketplace-filters'

export function Tiles({ filters }: { filters: MarketplaceFilters }) {
  const { t } = useTranslation()
  const m = useCourses(filters).query.data?.meta
  if (!m)
    return (
      <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
        {Array.from({ length: 4 }, (_, i) => (
          <div key={i} className="h-28 animate-pulse rounded-2xl bg-slate-100" />
        ))}
      </div>
    )
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      <StatTile label={t('marketplace.tiles.published')} value={formatNumber(m.published)} sub={t('marketplace.tiles.draft', { count: m.draft })} />
      <StatTile label={t('marketplace.tiles.buyers')} value={formatNumber(m.buyers)} sub={t('marketplace.tiles.buyersSub')} />
      <StatTile label={t('marketplace.tiles.revenue')} value={formatMoney(m.revenue)} sub={t('marketplace.tiles.revenueSub')} valueClassName="text-emerald-600" />
      <StatTile
        label={t('marketplace.tiles.requests')}
        value={formatNumber(m.requests)}
        sub={t('marketplace.tiles.requestsSub')}
        valueClassName={m.requests ? 'text-amber-600' : undefined}
      />
    </div>
  )
}
