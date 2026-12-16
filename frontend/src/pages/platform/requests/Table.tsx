/* Заявки: номер и дата, центр (город, направление), владелец и контакты, комментарий, статус. У заявки на рассмотрении —
   «Одобрить…» и в меню «Отклонить…»; у одобренной — переход к центру в реестре. Страницы — на сервере. */
import { Building2, XCircle } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import type { RowAction } from '@/global/components/RowActions'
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
  const navigate = useNavigate()
  const query = useConnectRequests(f)
  const data = query.data
  const columns: Column<ConnectRequest>[] = [
    {
      key: 'number',
      header: t('requests.columns.number'),
      className: 'whitespace-nowrap',
      cell: r => (
        <>
          <div className="font-semibold text-heading">{r.number}</div>
          <div className="text-[11px] text-slate-400">{formatDateTime(r.createdAt)}</div>
        </>
      ),
    },
    {
      key: 'center',
      header: t('requests.columns.center'),
      card: 'title',
      className: 'min-w-40 whitespace-normal!',
      cell: r => (
        <>
          <div className="font-semibold text-heading">{r.centerName}</div>
          <div className="text-[11px] text-slate-400">{[r.city, r.direction].filter(Boolean).join(' · ')}</div>
        </>
      ),
    },
    {
      key: 'owner',
      header: t('requests.columns.owner'),
      className: 'whitespace-normal!',
      cell: r => (
        <>
          <div className="text-heading">{r.ownerName}</div>
          <div className="text-[11px] text-slate-500">{formatPhone(r.phone)}</div>
          {r.email && <div className="text-[11px] break-all text-slate-400">{r.email}</div>}
        </>
      ),
    },
    {
      key: 'comment',
      header: t('requests.columns.comment'),
      className: 'min-w-40 max-w-64 whitespace-normal! text-slate-600',
      cell: r => r.comment || <span className="text-slate-300">—</span>,
    },
    {
      key: 'status',
      header: t('requests.columns.status'),
      className: 'max-w-48 whitespace-normal!',
      cell: r => (
        <>
          <StatusBadge tone={TONE[r.status]}>{t(`requests.statuses.${r.status}`)}</StatusBadge>
          {r.status === 'declined' && r.declineReason && <div className="mt-1 text-[11px] text-slate-500">{r.declineReason}</div>}
        </>
      ),
    },
  ]

  const actions = (r: ConnectRequest): RowAction[] =>
    r.status === 'pending'
      ? [{ label: t('requests.decline'), hint: t('requests.declineHint'), icon: XCircle, onSelect: () => onDecline(r) }]
      : r.status === 'processed'
        ? [{ label: t('requests.openCenter'), icon: Building2, onSelect: () => navigate(`/platform/centers?q=${encodeURIComponent(r.centerName)}`) }]
        : []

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
          actions={actions}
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
    </>
  )
}
