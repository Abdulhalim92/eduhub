/* «Заявки» (PLT-MKT-070): заявки центров на этот курс. Новая заявка — счёт, списание с баланса, бесплатно (причина) или отказ (причина). */
import { BadgeCheck, Ban, Receipt, Wallet } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { FilterChip } from '@/global/components/filters'
import { Panel } from '@/global/components/Panel'
import type { RowAction } from '@/global/components/RowActions'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatDay } from '@/lib/format'
import { useGetCourseRequestsQuery, useProcessRequestMutation } from '../api/courseApi'
import type { CourseRequest, RequestAction, RequestStatus } from '../api/types'
import { ReasonDialog } from './dialogs'

const STATUSES = ['all', 'new', 'invoiced', 'fulfilled', 'rejected'] as const
const TONE: Record<RequestStatus, BadgeTone> = { new: 'amber', invoiced: 'indigo', fulfilled: 'emerald', rejected: 'slate' }

export function Requests({ courseId }: { courseId: number }) {
  const { t } = useTranslation()
  const [status, setStatus] = useState<(typeof STATUSES)[number]>('all')
  const { data, error, refetch } = useGetCourseRequestsQuery({ courseId, status })
  const [processRequest, { isLoading: busy }] = useProcessRequestMutation()
  const [withReason, setWithReason] = useState<{ r: CourseRequest; action: 'bonus' | 'reject' } | null>(null)

  const process = (r: CourseRequest, action: RequestAction, reason = '') =>
    processRequest({ id: r.id, action, reason })
      .unwrap()
      .then(() => toast.success(t(`course.requests.done.${action}`, { name: r.centerName })))

  const columns: Column<CourseRequest>[] = [
    {
      key: 'center',
      header: t('course.requests.center'),
      card: 'title',
      cell: r => (
        <>
          <div className="font-semibold text-heading">{r.centerName}</div>
          <div className="text-[11px] text-slate-400">{r.city}</div>
        </>
      ),
    },
    { key: 'date', header: t('course.requests.date'), cell: r => formatDay(r.createdAt) },
    { key: 'status', header: t('course.requests.status'), cell: r => <StatusBadge tone={TONE[r.status]}>{t(`course.requests.statuses.${r.status}`)}</StatusBadge> },
    {
      key: 'note',
      header: t('course.requests.note'),
      className: 'max-w-64 whitespace-normal!',
      cell: r => <span className="text-[11px] text-slate-500">{[r.note, r.invoiceId, r.reason].filter(Boolean).join(' · ') || '—'}</span>,
    },
  ]

  const actions = (r: CourseRequest): RowAction[] =>
    r.status !== 'new'
      ? []
      : [
          { label: t('course.requests.invoice'), hint: t('course.requests.invoiceHint'), icon: Receipt, onSelect: () => process(r, 'invoice').catch(e => toast.error(errorMessage(e, t('common.saveError')))) },
          { label: t('course.requests.balance'), hint: t('course.requests.balanceHint'), icon: Wallet, onSelect: () => process(r, 'balance').catch(e => toast.error(errorMessage(e, t('common.saveError')))) },
          { label: t('course.requests.bonus'), hint: t('course.requests.bonusHint'), icon: BadgeCheck, onSelect: () => setWithReason({ r, action: 'bonus' }) },
          { label: t('course.requests.reject'), hint: t('course.requests.rejectHint'), icon: Ban, onSelect: () => setWithReason({ r, action: 'reject' }) },
        ]

  return (
    <Panel className="overflow-hidden">
      <div className="flex flex-wrap gap-2 border-b border-slate-100 px-4 py-3 sm:px-6" role="group" aria-label={t('course.requests.status')}>
        {STATUSES.map(s => (
          <FilterChip key={s} active={status === s} onClick={() => setStatus(s)}>
            {s === 'all' || !data ? t(`course.requests.statuses.${s}`) : t('course.requests.count', { label: t(`course.requests.statuses.${s}`), count: data.counts[s] })}
          </FilterChip>
        ))}
      </div>
      <DataTable
        data={data?.items}
        columns={columns}
        rowKey={r => r.id}
        rowLabel={r => r.centerName}
        error={error}
        onRetry={refetch}
        empty={{ text: t('course.requests.empty') }}
        actions={actions}
        tableFrom="lg"
      />
      <ReasonDialog
        open={!!withReason}
        title={withReason ? t(`course.requests.${withReason.action}Title`, { name: withReason.r.centerName }) : ''}
        text={withReason?.action === 'reject' ? t('course.requests.rejectText') : t('course.requests.bonusText')}
        submit={withReason ? t(`course.requests.${withReason.action}`) : ''}
        busy={busy}
        onClose={() => setWithReason(null)}
        onSave={reason => process(withReason!.r, withReason!.action, reason)}
      />
    </Panel>
  )
}
