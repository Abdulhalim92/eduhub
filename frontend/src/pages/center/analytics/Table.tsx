/* Рейтинг: место, ученик, группа, филиал, баллы, статус. Порядок — с сервера (по убыванию баллов). */
import { useTranslation } from 'react-i18next'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import { Person } from '@/global/components/Person'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { UserStatusBadge } from '@/features/cabinet/UserStatusBadge'
import { formatNumber } from '@/lib/format'
import type { RatedStudent } from './api/types'
import { useAnalytics, type AnalyticsFilters } from './use-analytics-filters'

export function Table({ filters: f }: { filters: AnalyticsFilters }) {
  const { t } = useTranslation()
  const query = useAnalytics(f)
  const data = query.data
  const columns: Column<RatedStudent>[] = [
    { key: 'rank', header: '#', className: 'w-10 tabular-nums text-slate-400', cell: s => s.rank },
    { key: 'name', header: t('analytics.columns.student'), card: 'title', cell: s => <Person name={s.name} /> },
    { key: 'group', header: t('analytics.columns.group'), cell: s => s.group || '—' },
    { key: 'branch', header: t('analytics.columns.branch'), className: 'text-slate-500', cell: s => s.branch || '—' },
    { key: 'coin', header: t('analytics.columns.coin'), align: 'right', cell: s => <span className="font-bold tabular-nums text-heading">{formatNumber(s.coin)}</span> },
    { key: 'status', header: t('analytics.columns.status'), cell: s => <UserStatusBadge status={s.status} /> },
  ]
  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data?.items}
          columns={columns}
          rowKey={s => s.id}
          rowLabel={s => s.name}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: f.isFiltered() ? t('analytics.emptyFiltered') : t('analytics.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          refreshing={isShowingPrevious(query)}
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
    </>
  )
}
