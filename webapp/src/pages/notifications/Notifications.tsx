/* Уведомления (ученик; позже — родитель и преподаватель): новые сверху, по 10 на странице. Текст — как прислал сервер, выводится как текст. */
import { useTranslation } from 'react-i18next'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useMyNotificationsQuery } from './api/notificationsApi'

export function Notifications() {
  const { t } = useTranslation()
  const dates = useDates()
  const q = useMyNotificationsQuery()
  const filters = useUrlFilters({})

  if (q.error && !q.data) return <Panel><QueryError error={q.error} onRetry={() => q.refetch()} /></Panel>
  if (!q.data) return <Panel><ListSkeleton cards /></Panel>

  const sorted = [...q.data].sort((a, b) => b.createdAt.localeCompare(a.createdAt) || b.id - a.id)
  const view = paginate(sorted, filters.page, PAGE_SIZE)

  return (
    <Panel className="overflow-hidden">
      {view.total === 0 ? (
        <ListEmpty text={t('notifications.empty')} />
      ) : (
        <ul className="divide-y divide-slate-100">
          {view.items.map(n => (
            <li key={n.id} className="flex flex-col gap-1.5 px-4 py-3.5 sm:px-6">
              <p className="text-sm whitespace-pre-line text-heading">{n.body}</p>
              <div className="flex flex-wrap items-center gap-2 text-[11px] text-slate-500">
                <span>{dates.dateTime(n.createdAt)}</span>
                {n.status === 'pending' && <StatusBadge tone="slate">{t('notifications.pending')}</StatusBadge>}
                {n.status === 'failed' && <StatusBadge tone="rose">{t('notifications.failed')}</StatusBadge>}
              </div>
            </li>
          ))}
        </ul>
      )}
      <Pager page={view.page} total={view.total} onPage={filters.setPage} />
    </Panel>
  )
}
