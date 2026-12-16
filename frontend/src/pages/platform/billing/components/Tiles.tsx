/* Плитки реестра: ждут оплаты, просрочено, оплачено за 30 дней, всего счетов (по выбранному типу и поиску). */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import { formatMoney, formatNumber } from '@/lib/format'
import { useInvoices, type BillingFilters } from '../use-billing-filters'

export function Tiles({ filters }: { filters: BillingFilters }) {
  const { t } = useTranslation()
  const m = useInvoices(filters).query.data?.summary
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
      <StatTile label={t('invoices.tiles.pending')} value={formatMoney(m.pendingSum)} sub={t('invoices.tiles.pendingSub', { count: m.pendingCount })} />
      <StatTile
        label={t('invoices.tiles.overdue')}
        value={formatMoney(m.overdueSum)}
        sub={m.overdueCount ? t('invoices.tiles.pendingSub', { count: m.overdueCount }) : t('invoices.tiles.overdueNone')}
        valueClassName={m.overdueCount ? 'text-rose-600' : undefined}
      />
      <StatTile label={t('invoices.tiles.paid30')} value={formatMoney(m.paid30)} sub={t('invoices.tiles.paid30Sub')} valueClassName="text-emerald-600" />
      <StatTile label={t('invoices.tiles.total')} value={formatNumber(m.total)} sub={t('invoices.tiles.totalSub')} />
    </div>
  )
}
