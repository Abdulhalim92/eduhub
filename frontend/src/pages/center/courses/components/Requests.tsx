/* «Заявки»: курс, дата, статус, счёт. «Новая» — можно отменить; «Счёт выставлен» — оплата онлайн; «Отклонена» — с причиной (PLT-MKT-060). */
import { CreditCard, X } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Panel } from '@/global/components/Panel'
import type { RowAction } from '@/global/components/RowActions'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatDay, formatMoney } from '@/lib/format'
import { useCancelRequestMutation, useGetCenterRequestsQuery, usePayRequestOnlineMutation } from '../api/coursesApi'
import type { CenterRequest, CenterRequestStatus } from '../api/types'

const TONE: Record<CenterRequestStatus, BadgeTone> = { new: 'indigo', invoiced: 'amber', fulfilled: 'emerald', rejected: 'rose' }

export function Requests({ centerId }: { centerId: number }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const query = useGetCenterRequestsQuery(centerId)
  const [cancel] = useCancelRequestMutation()
  const [pay] = usePayRequestOnlineMutation()
  const title = (r: CenterRequest) => r.course?.title ?? `#${r.courseId}`

  const act = async (run: () => Promise<unknown>, done: string) => {
    try {
      await run()
      toast.success(done)
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  const columns: Column<CenterRequest>[] = [
    { key: 'course', header: t('centerCourses.requests.course'), card: 'title', className: 'min-w-44 whitespace-normal!', cell: r => <span className="font-semibold text-heading">{title(r)}</span> },
    { key: 'date', header: t('centerCourses.requests.date'), cell: r => formatDay(r.createdAt) },
    {
      key: 'status',
      header: t('centerCourses.requests.status'),
      className: 'max-w-64 whitespace-normal!',
      cell: r => (
        <>
          <StatusBadge tone={TONE[r.status]}>{t(`course.requests.statuses.${r.status}`)}</StatusBadge>
          {r.status === 'rejected' && r.reason && <span className="mt-1 block text-[11px] text-rose-700">{t('centerCourses.requests.reason', { reason: r.reason })}</span>}
        </>
      ),
    },
    {
      key: 'invoice',
      header: t('centerCourses.requests.invoice'),
      cell: r =>
        r.invoice ? (
          <>
            <div className="tabular-nums">{r.invoice.id}</div>
            <div className="text-[11px] font-semibold text-heading tabular-nums">{formatMoney(r.invoice.amount)}</div>
          </>
        ) : (
          (r.invoiceId ?? '—')
        ),
    },
  ]

  const actions = (r: CenterRequest): RowAction[] =>
    r.status === 'new'
      ? [{ label: t('centerCourses.requests.cancel'), hint: t('centerCourses.requests.cancelHint'), icon: X, onSelect: () => act(() => cancel({ centerId, id: r.id }).unwrap(), t('centerCourses.requests.cancelled')) }]
      : r.status === 'invoiced'
        ? [{ label: t('centerCourses.requests.pay'), hint: t('centerCourses.requests.payHint'), icon: CreditCard, onSelect: () => act(() => pay({ centerId, id: r.id }).unwrap(), t('centerCourses.requests.paid', { title: title(r) })) }]
        : []

  return (
    <Panel className="overflow-hidden">
      <DataTable
        data={query.data}
        columns={columns}
        rowKey={r => r.id}
        rowLabel={title}
        error={query.error}
        onRetry={query.refetch}
        empty={{ text: t('centerCourses.requests.empty') }}
        actions={center?.status === 'active' ? actions : undefined}
      />
    </Panel>
  )
}
