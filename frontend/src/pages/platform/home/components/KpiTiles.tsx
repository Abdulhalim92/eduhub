/* Плитки «Главной» (PLT-DSH-010): центры, активные подписки, выручка по тарифам, остаток SMS — по данным сервера. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import { formatMoney, formatNumber } from '@/lib/format'
import { useGetKpiQuery } from '../api/homeApi'

const POSITIVE = 'font-medium text-emerald-600'

export function KpiTiles() {
  const { t } = useTranslation()
  const { data: k, error } = useGetKpiQuery()
  if (!k && !error)
    return (
      <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4" aria-busy>
        {Array.from({ length: 4 }, (_, i) => (
          <div key={i} className="h-28 animate-pulse rounded-2xl bg-slate-100" />
        ))}
      </div>
    )
  const v = (n: number | undefined) => (n === undefined ? '—' : formatNumber(n))
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      <StatTile
        label={t('home.kpi.centers')}
        value={v(k?.centers)}
        to="/platform/centers"
        sub={k ? t('home.kpi.centersSub', { count: k.newMonth }) : t('common.loadError')}
        subClassName={k?.newMonth ? POSITIVE : undefined}
      />
      <StatTile to="/platform/centers" label={t('home.kpi.subscriptions')} value={v(k?.activeSubs)} sub={k ? t('home.kpi.subscriptionsSub', { pct: k.activeSharePct }) : ''} />
      <StatTile to="/platform/plans" label={t('home.kpi.revenue')} value={k ? formatMoney(k.mrr) : '—'} sub={k ? t('home.kpi.revenueSub', { count: k.paidCenters }) : ''} />
      <StatTile
        label={t('home.kpi.sms')}
        to={k?.smsLowPackages ? '/platform/sms?status=low' : '/platform/sms'}
        value={k ? t('common.count.pcs', { value: formatNumber(k.smsLeft) }) : '—'}
        sub={k ? (k.smsLowPackages ? t('home.kpi.smsLow', { count: k.smsLowPackages }) : t('home.kpi.smsOk')) : ''}
        subClassName={k?.smsLowPackages ? 'font-medium text-amber-600' : undefined}
      />
    </div>
  )
}
