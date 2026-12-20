/* Записи журнала: время, действие (с причиной), объект, кто. Клик по строке открывает запись целиком:
   IP и устройство, причина, «Было → Стало». Страницы — на сервере. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { isShowingPrevious } from '@/api/query-state'
import { DetailRow, DetailSection, DetailSheet } from '@/global/components/DetailSheet'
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
  const [open, setOpen] = useState<AuditEntry | null>(null)
  const entity = (type: string) => t(`audit.entities.${type}`, { defaultValue: type })
  const columns: Column<AuditEntry>[] = [
    { key: 'at', header: t('audit.columns.at'), className: 'text-slate-500 tabular-nums', cell: e => formatDateTime(e.at) },
    {
      key: 'action',
      header: t('audit.columns.action'),
      card: 'title',
      className: 'min-w-56 max-w-md whitespace-normal!',
      cell: e => (
        <>
          <div className="font-semibold text-heading">{actionLabel(t, e.action)}</div>
          {e.reason && <div className="line-clamp-1 text-[11px] text-slate-400">{e.reason}</div>}
        </>
      ),
    },
    {
      key: 'entity',
      header: t('audit.columns.entity'),
      cell: e => (
        <>
          <div className="text-heading">{e.entity.name || '—'}</div>
          <div className="text-[11px] text-slate-400">{entity(e.entity.type)}</div>
        </>
      ),
    },
    {
      key: 'actor',
      header: t('audit.columns.actor'),
      cell: e => (
        <>
          <div className="text-heading">{e.actor.name}</div>
          <div className="text-[11px] text-slate-400">{e.actor.role}</div>
        </>
      ),
    },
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
          onRowClick={setOpen}
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
      {data && data.total !== data.allTotal && <p className="px-4 pb-4 text-[11px] text-slate-400 sm:px-6">{t('audit.allTotal', { value: formatNumber(data.allTotal) })}</p>}
      {open && (
        <DetailSheet open onClose={() => setOpen(null)} eyebrow={t('audit.sheet.eyebrow')} title={actionLabel(t, open.action)} subtitle={formatDateTime(open.at)}>
          <DetailSection>
            <DetailRow label={t('audit.sheet.object')}>
              {open.entity.name || '—'} <span className="font-normal text-slate-400">· {entity(open.entity.type)}</span>
            </DetailRow>
            <DetailRow label={t('audit.sheet.who')}>
              {open.actor.name} <span className="font-normal text-slate-400">· {open.actor.role}</span>
            </DetailRow>
            <DetailRow label={t('audit.sheet.ip')}>{open.ip ?? '—'}</DetailRow>
            {open.device && (
              <DetailRow label={t('audit.sheet.device')} block>
                <span className="font-normal text-slate-600">{open.device}</span>
              </DetailRow>
            )}
            {open.reason && (
              <DetailRow label={t('audit.sheet.reason')} block>
                {open.reason}
              </DetailRow>
            )}
          </DetailSection>
          <DetailSection title={t('audit.sheet.change')}>
            <div className="px-4 py-3">
              <Change e={open} />
            </div>
          </DetailSection>
        </DetailSheet>
      )}
    </>
  )
}
