/* Начисления по месяцам: стоимость, скидка, оплачено, остаток и статус; фильтр «Все / К оплате», по 10 на странице.
   Неоплаченный месяц можно частично закрыть баллами (CTR-FIN-030): кнопка — только если сервер разрешает (maxPoints > 0).
   Остальные действия по месяцу передаёт экран (actions). */
import { useState, type ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { FilterChip } from '@/global/components/filters'
import { Fact, ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { paginate } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import type { Charge } from '../types'
import type { PayPoints } from './PayPointsDialog'
import { chargeStatus } from '../lib/charges'
import { suggestedPoints } from '../lib/points'
import type { FinanceFilters } from './FinanceView'
import { PayPointsDialog } from './PayPointsDialog'

type Q = { data?: Charge[]; error?: unknown; refetch: () => unknown }

/** actions — дополнительные действия по неоплаченному месяцу (у родителя — оплата картой и заявка о переводе). */
export function Charges({ q, balance, filters, pay, hint, actions }: { q: Q; balance: number; filters: FinanceFilters; pay: PayPoints; hint: string; actions?: (c: Charge) => ReactNode }) {
  const { t } = useTranslation()
  const dates = useDates()
  const [paying, setPaying] = useState<Charge | null>(null)
  const show = filters.values.show
  const filtered = show === 'due'

  // новые месяцы сверху; при равном месяце — по группе и id, чтобы порядок не менялся между загрузками
  const sorted = [...(q.data ?? [])].sort((a, b) => b.period.localeCompare(a.period) || (a.groupName ?? '').localeCompare(b.groupName ?? '') || a.id - b.id)
  const list = filtered ? sorted.filter(c => c.outstanding > 0) : sorted
  const view = paginate(list, filters.page, PAGE_SIZE)

  return (
    <Panel className="flex min-h-64 flex-col overflow-hidden">
      <div className="flex flex-col gap-2 border-b border-slate-100 px-4 py-3 sm:px-6">
        <div role="group" aria-label={t('student.finance.filter')} className="flex flex-wrap gap-2">
          <FilterChip active={!filtered} onClick={() => filters.set('show', 'all')}>
            {t('student.finance.all')}
          </FilterChip>
          <FilterChip active={filtered} onClick={() => filters.set('show', 'due')}>
            {t('student.finance.due')}
          </FilterChip>
        </div>
        <p className="text-[11px] text-slate-500">{hint}</p>
      </div>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton cards />
      ) : view.total === 0 ? (
        <ListEmpty text={filtered ? t('student.finance.chargesEmptyDue') : t('student.finance.chargesEmpty')} onReset={filtered ? () => filters.set('show', 'all') : undefined} />
      ) : (
        <ul className="flex-1 divide-y divide-slate-100">
          {view.items.map(c => {
            const st = chargeStatus(c)
            return (
              <li key={c.id} className="flex flex-col gap-3 px-4 py-4 sm:px-6">
                <div className="flex flex-wrap items-start justify-between gap-2">
                  <div className="min-w-0">
                    <div className="text-sm font-bold text-heading first-letter:uppercase">{dates.period(c.period)}</div>
                    {c.groupName && <div className="truncate text-[11px] text-slate-500">{c.groupName}</div>}
                  </div>
                  <StatusBadge tone={st.tone}>{t(st.key)}</StatusBadge>
                </div>
                <dl className="grid grid-cols-2 gap-3 sm:grid-cols-4">
                  <Fact label={t('student.finance.total')}>{formatMoney(c.total)}</Fact>
                  <Fact label={t('student.finance.discount')}>{c.discount > 0 ? formatMoney(c.discount) : '—'}</Fact>
                  <Fact label={t('student.finance.paid')}>{formatMoney(c.paid)}</Fact>
                  <Fact label={t('student.finance.outstanding')}>
                    <span className={c.outstanding > 0 ? 'font-bold text-rose-600' : undefined}>{formatMoney(c.outstanding)}</span>
                  </Fact>
                </dl>
                {c.outstanding > 0 && (
                  <div className="flex flex-col gap-2 sm:flex-row sm:flex-wrap">
                    {actions?.(c)}
                    {suggestedPoints(c, balance) > 0 && (
                      <Button variant="outline" size="lg" className="w-full sm:w-auto" onClick={() => setPaying(c)}>
                        {t('student.finance.payPoints')}
                      </Button>
                    )}
                  </div>
                )}
              </li>
            )
          })}
        </ul>
      )}
      <Pager page={view.page} total={view.total} onPage={filters.setPage} />
      {paying && <PayPointsDialog charge={paying} balance={balance} pay={pay} onClose={() => setPaying(null)} />}
    </Panel>
  )
}
