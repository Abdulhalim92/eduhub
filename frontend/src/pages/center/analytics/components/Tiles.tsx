/* Итоги (CTR-COI-010): учеников, остаток баллов, в среднем на ученика, всего выдано, потрачено на оплату, сгорело по сроку. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import { formatNumber } from '@/lib/format'
import { useAnalytics, type AnalyticsFilters } from '../use-analytics-filters'

export function Tiles({ filters }: { filters: AnalyticsFilters }) {
  const { t } = useTranslation()
  const totals = useAnalytics(filters).data?.totals
  if (!totals) return <div className="h-28 animate-pulse rounded-2xl bg-slate-100" aria-busy />
  return (
    <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 sm:gap-4 2xl:grid-cols-6">
      <StatTile label={t('analytics.tiles.students')} value={formatNumber(totals.students)} sub={t('analytics.tiles.studentsSub')} />
      <StatTile label={t('analytics.tiles.coin')} value={formatNumber(totals.coin)} sub={t('analytics.tiles.coinSub')} />
      <StatTile label={t('analytics.tiles.avg')} value={formatNumber(totals.avg)} sub={t('analytics.tiles.avgSub')} />
      <StatTile label={t('analytics.tiles.granted')} value={formatNumber(totals.granted)} sub={t('analytics.tiles.grantedSub')} />
      <StatTile label={t('analytics.tiles.spent')} value={formatNumber(totals.spent)} sub={t('analytics.tiles.spentSub')} />
      <StatTile label={t('analytics.tiles.burned')} value={formatNumber(totals.burned)} sub={t('analytics.tiles.burnedSub')} />
    </div>
  )
}
