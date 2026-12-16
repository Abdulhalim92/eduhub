/* Записи журнала: время, кто, IP и устройство, действие, объект, «Было → Стало», причина. Страницы — на сервере. */
import { useTranslation } from 'react-i18next'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatDateTime, formatNumber } from '@/lib/format'
import type { AuditEntry } from './api/types'
import { Change } from './components/Change'
import { actionLabel } from './components/labels'
import { useAudit, type AuditFilters } from './use-audit-filters'

export function Table({ filters: f }: { filters: AuditFilters }) {
  const { t } = useTranslation()
  const query = useAudit(f)
  const data = query.data
  const entity = (type: string) => t(`audit.entities.${type}`, { defaultValue: type })
  const columns: Column<AuditEntry>[] = [
    { key: 'at', header: t('audit.columns.at'), className: 'whitespace-nowrap text-slate-600', cell: e => formatDateTime(e.at) },
    {
      key: 'actor',
      header: t('audit.columns.actor'),
      cell: e => (
        <>
          <div className="font-semibold text-heading">{e.actor.name}</div>
          <div className="text-[11px] text-slate-400">{e.actor.role}</div>
        </>
      ),
    },
    {
      key: 'ip',
      header: t('audit.columns.ip'),
      card: 'hidden',
      className: 'max-w-44 whitespace-normal! text-slate-500',
      cell: e => (
        <>
          <div>{e.ip ?? '—'}</div>
          {e.device && (
            <div className="truncate text-[11px] text-slate-400" title={e.device}>
              {e.device}
            </div>
          )}
        </>
      ),
    },
    { key: 'action', header: t('audit.columns.action'), card: 'title', className: 'font-medium text-heading', cell: e => actionLabel(t, e.action) },
    {
      key: 'entity',
      header: t('audit.columns.entity'),
      cell: e => (
        <>
          <div className="text-heading">{e.entity.name}</div>
          <div className="text-[11px] text-slate-400">{entity(e.entity.type)}</div>
        </>
      ),
    },
    { key: 'change', header: t('audit.columns.change'), className: 'min-w-56 whitespace-normal!', cell: e => <Change e={e} /> },
    { key: 'reason', header: t('audit.columns.reason'), className: 'min-w-48 whitespace-normal! text-slate-600', cell: e => e.reason || <span className="text-slate-300">—</span> },
  ]
  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data?.items}
          columns={columns}
          rowKey={e => e.id}
          rowLabel={e => `${formatDateTime(e.at)} · ${actionLabel(t, e.action)}`}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: t('audit.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          refreshing={isShowingPrevious(query)}
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
      {data && data.total !== data.allTotal && <p className="px-4 pb-4 text-[11px] text-slate-400 sm:px-6">{t('audit.allTotal', { value: formatNumber(data.allTotal) })}</p>}
    </>
  )
}
