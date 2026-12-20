/* Квитанции ученика: номер, дата, назначение, сумма, способ оплаты и статус (возврат — отдельной меткой). Новые сверху, по 10. */
import { useTranslation } from 'react-i18next'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { paginate } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import type { FinanceResponse } from '../../api/types'

type Q = { data?: FinanceResponse; error?: unknown; refetch: () => unknown }
const METHODS = ['cash', 'card', 'acq', 'points'] as const

export function Receipts({ q, page, onPage }: { q: Q; page: number; onPage: (p: number) => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const sorted = [...(q.data?.receipts ?? [])].sort((a, b) => b.createdAt.localeCompare(a.createdAt) || b.id - a.id)
  const view = paginate(sorted, page, PAGE_SIZE)
  const method = (m: string) => t(`student.finance.methods.${(METHODS as readonly string[]).includes(m) ? (m as (typeof METHODS)[number]) : 'other'}`)

  return (
    <Panel className="flex min-h-64 flex-col overflow-hidden">
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton cards />
      ) : view.total === 0 ? (
        <ListEmpty text={t('student.finance.receiptsEmpty')} />
      ) : (
        <ul className="flex-1 divide-y divide-slate-100">
          {view.items.map(r => {
            const refunded = r.status === 'refunded'
            return (
              <li key={r.id} className="flex items-start justify-between gap-3 px-4 py-3.5 sm:px-6">
                <div className="min-w-0">
                  <div className="text-sm font-semibold text-heading">{r.purpose || t('student.finance.receiptNo', { no: r.receiptNo })}</div>
                  <div className="text-[11px] text-slate-500">
                    {t('student.finance.receiptNo', { no: r.receiptNo })} · {dates.dateTime(r.createdAt)}
                  </div>
                  <div className="text-[11px] text-slate-500">
                    {method(r.method)}
                    {r.lessons > 0 && ` · ${t('student.finance.lessons', { count: r.lessons })}`}
                    {r.discount > 0 && ` · ${t('student.finance.discount')}: ${formatMoney(r.discount)}`}
                  </div>
                </div>
                <div className="flex shrink-0 flex-col items-end gap-1">
                  <span className={refunded ? 'text-sm font-bold text-slate-400 line-through tabular-nums' : 'text-sm font-bold text-heading tabular-nums'}>{formatMoney(r.final)}</span>
                  <StatusBadge tone={refunded ? 'rose' : 'emerald'}>{refunded ? t('student.finance.refunded') : t('student.finance.paidStatus')}</StatusBadge>
                </div>
              </li>
            )
          })}
        </ul>
      )}
      <Pager page={view.page} total={view.total} onPage={onPage} />
    </Panel>
  )
}
