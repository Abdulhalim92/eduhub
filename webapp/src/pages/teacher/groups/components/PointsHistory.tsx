/* История бюджета баллов группы (LRN-TCH-070): все начисления в группе — преподавателем и администратором, новые сверху,
   постранично по 10 с сервера. После начисления список обновляется сам (тег PointGrants). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { useDates } from '@/lib/dates'
import { useGroupPointGrantsQuery } from '../../api/teacherApi'

export function PointsHistory({ groupId }: { groupId: number }) {
  const { t } = useTranslation()
  const dates = useDates()
  const [page, setPage] = useState(1)
  const q = useGroupPointGrantsQuery({ groupId, page })
  const data = q.currentData
  const items = data?.items ?? []

  return (
    <Panel className="overflow-hidden">
      <h2 className="px-4 pt-4 text-sm font-bold text-heading sm:px-5">{t('teacher.points.history')}</h2>
      {q.error && !data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !data ? (
        <ListSkeleton />
      ) : items.length === 0 ? (
        <ListEmpty text={t('teacher.points.historyEmpty')} />
      ) : (
        <>
          <ul className="mt-2 divide-y divide-slate-100">
            {items.map(g => (
              <li key={g.id} className="flex items-center gap-3 px-4 py-3 sm:px-5">
                <div className="min-w-0 flex-1">
                  <div className="truncate text-sm font-semibold text-heading">{g.studentName}</div>
                  <div className="mt-0.5 truncate text-[11px] text-slate-500">
                    {dates.dateTime(g.at)} · {g.reason}
                  </div>
                </div>
                <span className="text-sm font-bold text-emerald-700 tabular-nums">+{g.amount}</span>
              </li>
            ))}
          </ul>
          <Pager page={page} total={data.total} pageSize={data.pageSize} onPage={setPage} />
        </>
      )}
    </Panel>
  )
}
