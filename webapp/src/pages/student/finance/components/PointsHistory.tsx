/* Достижения: начисленные баллы с причиной и датой (GET /me/points → achievements). Списания баллами — в квитанциях. Новые сверху, по 10. */
import { useTranslation } from 'react-i18next'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { paginate } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { formatNumber } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import { cn } from '@/lib/utils'
import type { PointsResponse } from '../../api/types'

type Q = { data?: PointsResponse; error?: unknown; refetch: () => unknown }

export function PointsHistory({ q, page, onPage }: { q: Q; page: number; onPage: (p: number) => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const sorted = [...(q.data?.achievements ?? [])].sort((a, b) => b.at.localeCompare(a.at))
  const view = paginate(sorted, page, PAGE_SIZE)

  return (
    <Panel className="flex min-h-64 flex-col overflow-hidden">
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton cards />
      ) : view.total === 0 ? (
        <ListEmpty text={t('student.finance.historyEmpty')} />
      ) : (
        <ul className="flex-1 divide-y divide-slate-100">
          {view.items.map((a, i) => (
            <li key={`${a.at}-${i}`} className="flex items-center justify-between gap-3 px-4 py-3.5 sm:px-6">
              <div className="min-w-0">
                <div className="truncate text-sm font-semibold text-heading">{a.reason}</div>
                <div className="text-[11px] text-slate-500">{dates.dateTime(a.at)}</div>
              </div>
              <span className={cn('shrink-0 text-sm font-bold tabular-nums', a.amount >= 0 ? 'text-emerald-600' : 'text-rose-600')}>
                {a.amount > 0 ? '+' : a.amount < 0 ? '−' : ''}
                {formatNumber(Math.abs(a.amount))}
              </span>
            </li>
          ))}
        </ul>
      )}
      <Pager page={view.page} total={view.total} onPage={onPage} />
    </Panel>
  )
}
