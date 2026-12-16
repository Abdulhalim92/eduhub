/* Отчёт о прибыли за месяц (CTR-FIN-080): поступления, баллы, расходы, зарплата, прибыль; по способам оплаты;
   несверенные платежи и самосверка (BR-040); возвраты. Все суммы считает сервер. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatTile } from '@/global/components/StatTile'
import { formatDay, formatMoney } from '@/lib/format'
import { useGetProfitQuery } from '../api/expensesApi'

export function Profit({ centerId, period }: { centerId: number; period: string }) {
  const { t } = useTranslation()
  const { data: r, error, refetch } = useGetProfitQuery({ centerId, period })
  if (error && !r)
    return (
      <Panel>
        <QueryError error={error} onRetry={() => refetch()} />
      </Panel>
    )
  if (!r) return <div className="h-48 animate-pulse rounded-2xl bg-slate-100" aria-busy />
  const methods = Object.entries(r.byMethod)
  return (
    <div className="flex flex-col gap-4">
      <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 sm:gap-4 xl:grid-cols-5">
        <StatTile label={t('expenses.profit.received')} value={formatMoney(r.moneyReceived)} sub={t('expenses.profit.receivedSub')} />
        <StatTile label={t('expenses.profit.expenses')} value={formatMoney(r.expensesTotal)} sub={t('expenses.profit.expensesSub', { direct: formatMoney(r.expensesDirect), salary: formatMoney(r.salary) })} />
        <StatTile label={t('expenses.profit.points')} value={formatMoney(r.pointsUsed + r.pointsPaid)} sub={t('expenses.profit.pointsSub', { discount: formatMoney(r.pointsUsed), paid: formatMoney(r.pointsPaid) })} />
        <StatTile label={t('expenses.profit.discounts')} value={formatMoney(r.discounts)} sub={t('expenses.profit.discountsSub')} />
        <StatTile
          label={t('expenses.profit.profit')}
          value={formatMoney(r.profit)}
          sub={t('expenses.profit.profitSub')}
          valueClassName={r.profit < 0 ? 'text-rose-600' : 'text-emerald-700'}
        />
      </div>
      <div className="grid grid-cols-1 gap-4 lg:grid-cols-2">
        <Panel className="flex flex-col gap-2 p-5" aria-labelledby="by-method">
          <h2 id="by-method" className="text-sm font-bold text-heading">
            {t('expenses.profit.byMethod')}
          </h2>
          {methods.length === 0 ? (
            <p className="text-xs text-slate-400">{t('expenses.profit.noPayments')}</p>
          ) : (
            <dl>
              {methods.map(([m, v]) => (
                <div key={m} className="flex justify-between border-b border-slate-100 py-1.5 text-xs">
                  <dt className="text-slate-500">{t(`cash.methods.${m}`, { defaultValue: m })}</dt>
                  <dd className="font-semibold tabular-nums text-heading">{formatMoney(v)}</dd>
                </div>
              ))}
            </dl>
          )}
          <p className="mt-2 text-[11px] text-slate-500">{t('expenses.profit.reconcile', { unreconciled: formatMoney(r.unreconciled), self: formatMoney(r.selfReconciled) })}</p>
        </Panel>
        <Panel className="flex flex-col gap-2 p-5" aria-labelledby="reversals">
          <h2 id="reversals" className="text-sm font-bold text-heading">
            {t('expenses.profit.reversals')}
          </h2>
          {r.reversals.length === 0 ? (
            <p className="text-xs text-slate-400">{t('expenses.profit.noReversals')}</p>
          ) : (
            <ul className="flex flex-col gap-2 text-xs">
              {r.reversals.map(v => (
                <li key={v.paymentId} className="flex justify-between gap-3">
                  <span className="min-w-0">
                    <span className="font-semibold text-heading">{v.receiptNo}</span>
                    <span className="block truncate text-[11px] text-slate-500">
                      {v.reversedAt ? `${formatDay(v.reversedAt)} · ` : ''}
                      {v.reason}
                    </span>
                  </span>
                  <span className="shrink-0 font-semibold text-rose-600 tabular-nums">−{formatMoney(v.amount)}</span>
                </li>
              ))}
            </ul>
          )}
        </Panel>
      </div>
    </div>
  )
}
