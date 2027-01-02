/* Вкладка «Выплаты»: способ получения (только маска реквизитов, BR-054) и история выплат центра, новые сверху, по 10 на странице.
   Строка выплаты раскрывается в начисления её месяца (выписка месяца с сервера, загружается при раскрытии). */
import { ChevronDown, Wallet } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import { cn } from '@/lib/utils'
import { usePayoutMethodQuery, useSalaryAccrualsQuery, useSalaryPayoutsQuery } from '../../api/teacherApi'
import { AccrualsList } from './AccrualsList'
import { PayoutMethodDialog } from './PayoutMethodDialog'

export function PayoutsTab() {
  const { t } = useTranslation()
  const dates = useDates()
  const method = usePayoutMethodQuery()
  const payouts = useSalaryPayoutsQuery()
  const [editing, setEditing] = useState(false)
  const [page, setPage] = useState(1)
  const [expanded, setExpanded] = useState<number | null>(null)
  const rows = [...(payouts.data ?? [])].sort((a, b) => b.paidAt.localeCompare(a.paidAt) || b.id - a.id)
  const m = method.data

  return (
    <div className="flex flex-col gap-4">
      <Panel className="p-4 sm:p-5">
        <div className="flex items-start gap-3">
          <span className="grid size-10 shrink-0 place-items-center rounded-xl bg-brand-light text-brand">
            <Wallet className="size-5" aria-hidden />
          </span>
          <div className="min-w-0 flex-1">
            <h2 className="text-sm font-bold text-heading">{t('teacher.income.method.title')}</h2>
            {method.error && !m ? (
              <QueryError error={method.error} onRetry={() => method.refetch()} />
            ) : !m ? (
              <div className="mt-1 h-4 w-40 animate-pulse rounded bg-slate-100" aria-busy />
            ) : m.method === '' ? (
              <p className="mt-0.5 text-xs text-slate-500">{t('teacher.income.method.none')}</p>
            ) : (
              <>
                <p className="mt-0.5 text-sm text-slate-700">
                  {t(`teacher.income.method.kinds.${m.method}`)}
                  {m.mask && <span className="font-semibold tabular-nums"> •• {m.mask}</span>}
                </p>
                {m.updatedAt && <p className="text-[11px] text-slate-500">{t('teacher.income.method.updated', { date: dates.date(m.updatedAt) })}</p>}
              </>
            )}
          </div>
          {m && (
            <Button variant="outline" size="sm" onClick={() => setEditing(true)}>
              {m.method === '' ? t('teacher.income.method.set') : t('teacher.income.method.change')}
            </Button>
          )}
        </div>
        <p className="mt-3 text-[11px] text-slate-500">{t('teacher.income.method.hint')}</p>
      </Panel>

      <Panel className="overflow-hidden">
        <h2 className="px-4 pt-4 text-sm font-bold text-heading sm:px-5">{t('teacher.income.history')}</h2>
        {payouts.error && !payouts.data ? (
          <QueryError error={payouts.error} onRetry={() => payouts.refetch()} />
        ) : !payouts.data ? (
          <ListSkeleton />
        ) : rows.length === 0 ? (
          <ListEmpty text={t('teacher.income.noPayouts')} />
        ) : (
          <>
            <ul className="mt-2 divide-y divide-slate-100">
              {rows.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(p => (
                <li key={p.id}>
                  <button
                    type="button"
                    aria-expanded={expanded === p.id}
                    onClick={() => setExpanded(e => (e === p.id ? null : p.id))}
                    className="flex w-full items-center gap-3 px-4 py-3 text-left transition hover:bg-slate-50 sm:px-5"
                  >
                    <div className="min-w-0 flex-1">
                      <div className="text-sm font-semibold text-heading first-letter:uppercase">{dates.period(p.period)}</div>
                      <div className="mt-0.5 text-[11px] text-slate-500">
                        {dates.date(p.paidAt)} · {t(`teacher.income.method.kinds.${p.method}`)}
                        {p.txNo && ` · ${t('teacher.income.txNo', { no: p.txNo })}`}
                      </div>
                    </div>
                    <span className="text-sm font-semibold text-emerald-700 tabular-nums">{formatMoney(p.amount)}</span>
                    <ChevronDown className={cn('size-4 shrink-0 text-slate-400 transition', expanded === p.id && 'rotate-180')} aria-hidden />
                  </button>
                  {expanded === p.id && <MonthAccruals period={p.period} />}
                </li>
              ))}
            </ul>
            <Pager page={page} total={rows.length} onPage={setPage} />
          </>
        )}
      </Panel>
      {editing && m && <PayoutMethodDialog current={m} onClose={() => setEditing(false)} />}
    </div>
  )
}

function MonthAccruals({ period }: { period: string }) {
  const q = useSalaryAccrualsQuery(period)
  if (q.error && !q.data) return <QueryError error={q.error} onRetry={() => q.refetch()} />
  if (!q.data) return <ListSkeleton />
  return <AccrualsList compact accruals={q.data.accruals ?? []} />
}
