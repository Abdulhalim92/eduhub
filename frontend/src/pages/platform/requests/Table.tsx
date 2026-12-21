/* Заявки: центр (город, направление), владелец, дата, статус. У заявки на рассмотрении — «Одобрить…» в строке;
   клик по строке открывает заявку целиком (контакты, комментарий, причина отклонения) с действиями. Страницы — на сервере. */
import { useState, type ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { isShowingPrevious } from '@/api/query-state'
import { DetailRow, DetailSection, DetailSheet } from '@/global/components/DetailSheet'
import { Pager } from '@/global/components/Pager'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { Button } from '@/components/ui/button'
import { formatDateTime, formatPhone } from '@/lib/format'
import type { ConnectRequest, RequestStatus } from './api/types'
import { useConnectRequests, type RequestsFilters } from './use-requests-filters'

const TONE: Record<RequestStatus, BadgeTone> = { pending: 'amber', processed: 'emerald', declined: 'slate' }

type Props = { filters: RequestsFilters; onApprove: (r: ConnectRequest) => void; onDecline: (r: ConnectRequest) => void }

export function Table({ filters: f, onApprove, onDecline }: Props) {
  const { t } = useTranslation()
  const query = useConnectRequests(f)
  const data = query.data
  const [openId, setOpenId] = useState<number | null>(null)
  // заявка из текущей выдачи: после одобрения или отклонения панель показывает новый статус
  const open = data?.items.find(r => r.id === openId) ?? null
  const status = (r: ConnectRequest) => <StatusBadge tone={TONE[r.status]}>{t(`requests.statuses.${r.status}`)}</StatusBadge>

  const columns: Column<ConnectRequest>[] = [
    {
      key: 'center',
      header: t('requests.columns.center'),
      card: 'title',
      className: 'min-w-44 whitespace-normal!',
      cell: r => (
        <>
          <div className="text-[13px] font-semibold text-heading">{r.centerName}</div>
          <div className="text-[11px] text-slate-400">{[r.city, r.direction].filter(Boolean).join(' · ')}</div>
        </>
      ),
    },
    {
      key: 'owner',
      header: t('requests.columns.owner'),
      cell: r => (
        <>
          <div className="text-heading">{r.ownerName}</div>
          <div className="text-[11px] text-slate-400">{formatPhone(r.phone)}</div>
        </>
      ),
    },
    { key: 'date', header: t('requests.columns.date'), className: 'text-slate-500 tabular-nums', cell: r => formatDateTime(r.createdAt) },
    { key: 'status', header: t('requests.columns.status'), cell: status },
  ]

  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data?.items}
          columns={columns}
          rowKey={r => r.id}
          rowLabel={r => `${r.number} · ${r.centerName}`}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: t(`requests.empty.${f.values.status as RequestStatus | 'all'}`), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          refreshing={isShowingPrevious(query)}
          onRowClick={r => setOpenId(r.id)}
          primaryAction={r =>
            r.status === 'pending' ? (
              <Button size="sm" onClick={() => onApprove(r)}>
                {t('requests.approve')}
              </Button>
            ) : null
          }
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
      <RequestSheet
        request={open}
        badge={open ? status(open) : null}
        onClose={() => setOpenId(null)}
        onApprove={r => {
          setOpenId(null)
          onApprove(r)
        }}
        onDecline={r => {
          setOpenId(null)
          onDecline(r)
        }}
      />
    </>
  )
}

function RequestSheet({
  request: r,
  badge,
  onClose,
  onApprove,
  onDecline,
}: {
  request: ConnectRequest | null
  badge: ReactNode
  onClose: () => void
  onApprove: (r: ConnectRequest) => void
  onDecline: (r: ConnectRequest) => void
}) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  if (!r) return null
  const footer =
    r.status === 'pending' ? (
      <>
        <Button variant="outline" onClick={() => onDecline(r)}>
          {t('requests.decline')}
        </Button>
        <Button onClick={() => onApprove(r)}>{t('requests.approve')}</Button>
      </>
    ) : r.status === 'processed' && r.centerId ? (
      <Button onClick={() => navigate(`/platform/centers/${r.centerId}`)}>{t('requests.sheet.openCenter')}</Button>
    ) : undefined
  return (
    <DetailSheet open onClose={onClose} eyebrow={t('requests.sheet.eyebrow')} title={r.centerName} subtitle={`${r.number} · ${formatDateTime(r.createdAt)}`} badge={badge} footer={footer}>
      <DetailSection title={t('requests.sheet.center')}>
        <DetailRow label={t('requests.sheet.city')}>{r.city || '—'}</DetailRow>
        <DetailRow label={t('requests.sheet.direction')}>{r.direction || '—'}</DetailRow>
      </DetailSection>
      <DetailSection title={t('requests.sheet.owner')}>
        <DetailRow label={t('requests.sheet.owner')}>{r.ownerName}</DetailRow>
        <DetailRow label={t('requests.sheet.phone')}>
          <a href={`tel:${r.phone.replace(/\s+/g, '')}`} className="text-brand hover:underline">
            {formatPhone(r.phone)}
          </a>
        </DetailRow>
        {r.email && <DetailRow label={t('requests.sheet.email')}>{r.email}</DetailRow>}
      </DetailSection>
      {(r.comment || r.declineReason) && (
        <DetailSection>
          {r.comment && (
            <DetailRow label={t('requests.sheet.comment')} block>
              {r.comment}
            </DetailRow>
          )}
          {r.declineReason && (
            <DetailRow label={t('requests.sheet.declineReason')} block>
              {r.declineReason}
            </DetailRow>
          )}
        </DetailSection>
      )}
    </DetailSheet>
  )
}
