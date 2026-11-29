/* Итоги по выборке: учеников, всего баллов у учеников, в среднем на ученика. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/components/StatTile'
import { formatNumber } from '@/lib/format'
import { useAnalytics, type AnalyticsFilters } from '../use-analytics-filters'

export function Tiles({ filters }: { filters: AnalyticsFilters }) {
  const { t } = useTranslation()
  const totals = useAnalytics(filters).data?.totals
  if (!totals) return <div className="h-28 animate-pulse rounded-2xl bg-slate-100" aria-busy />
  return (
    <div className="grid grid-cols-1 gap-3 sm:grid-cols-3 sm:gap-4">
      <StatTile label={t('analytics.tiles.students')} value={formatNumber(totals.students)} sub={t('analytics.tiles.studentsSub')} />
      <StatTile label={t('analytics.tiles.coin')} value={formatNumber(totals.coin)} sub={t('analytics.tiles.coinSub')} />
      <StatTile label={t('analytics.tiles.avg')} value={formatNumber(totals.avg)} sub={t('analytics.tiles.avgSub')} />
    </div>
  )
}
