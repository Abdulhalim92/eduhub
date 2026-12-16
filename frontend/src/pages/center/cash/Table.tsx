/* Платежи: чек, дата, ученик, назначение, способ, сумма (скидка баллами), статус, кассир. Действия: сверить, вернуть.
   Сервер отдаёт список целиком — страницы на клиенте. */
import { CheckCheck, Undo2 } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { FilterChip } from '@/global/components/filters'
import { Pager } from '@/global/components/Pager'
import type { RowAction } from '@/global/components/RowActions'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useNames } from '@/features/cabinet/use-names'
import { formatDateTime, formatMoney } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import { getSession } from '@/lib/session'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetPaymentsQuery, useReconcilePaymentMutation } from './api/cashApi'
import type { Payment } from './api/types'
import { PaymentStatus } from './components/cells'
import { RefundDialog } from './components/RefundDialog'

const STATUSES = ['', 'paid', 'refunded'] as const

export function Table() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const names = useNames()
  const f = useUrlFilters({ status: '' }, { status: STATUSES })
  const query = useGetPaymentsQuery({ centerId: center?.id ?? 0, status: f.values.status }, { skip: !center })
  const [reconcile] = useReconcilePaymentMutation()
  const [refunding, setRefunding] = useState<Payment | null>(null)
  const page = paginate(query.data ?? [], f.page, PAGE_SIZE)
  const me = getSession()?.name

  const doReconcile = async (p: Payment) => {
    if (!center) return
    try {
      await reconcile({ centerId: center.id, id: p.id, selfConfirm: p.cashierName === me }).unwrap()
      toast.success(t('cash.reconciled', { receipt: p.receiptNo }))
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  const columns: Column<Payment>[] = [
    { key: 'receipt', header: t('cash.columns.receipt'), card: 'title', className: 'font-semibold text-heading tabular-nums', cell: p => p.receiptNo },
    { key: 'at', header: t('cash.columns.at'), className: 'whitespace-nowrap text-slate-500', cell: p => formatDateTime(p.createdAt) },
    {
      key: 'student',
      header: t('cash.columns.student'),
      cell: p => (
        <>
          <div className="text-heading">{names.student(p.studentId, p.studentName)}</div>
          <div className="text-[11px] text-slate-400">{names.group(p.groupId, p.groupName)}</div>
        </>
      ),
    },
    { key: 'purpose', header: t('cash.columns.purpose'), className: 'max-w-52 whitespace-normal! text-slate-600', cell: p => p.purpose },
    { key: 'method', header: t('cash.columns.method'), cell: p => t(`cash.methods.${p.method}`) },
    {
      key: 'amount',
      header: t('cash.columns.amount'),
      align: 'right',
      cell: p => (
        <>
          <div className="font-bold tabular-nums text-heading">{formatMoney(p.final)}</div>
          {p.discount > 0 && <div className="text-[11px] text-slate-400">{t('cash.discount', { amount: formatMoney(p.discount), coin: p.discountCoin })}</div>}
        </>
      ),
    },
    {
      key: 'status',
      header: t('cash.columns.status'),
      cell: p => (
        <>
          <PaymentStatus p={p} />
          {p.refundReason && <div className="mt-1 max-w-48 text-[11px] whitespace-normal text-rose-700">{p.refundReason}</div>}
        </>
      ),
    },
    { key: 'cashier', header: t('cash.columns.cashier'), className: 'text-slate-500', cell: p => p.cashierName || '—' },
  ]

  const actions = (p: Payment): RowAction[] =>
    p.status !== 'paid'
      ? []
      : [
          ...(p.reconciledAt ? [] : [{ label: t('cash.menu.reconcile'), hint: p.cashierName === me ? t('cash.menu.reconcileSelf') : t('cash.menu.reconcileHint'), icon: CheckCheck, onSelect: () => doReconcile(p) }]),
          { label: t('cash.menu.refund'), hint: t('cash.menu.refundHint'), icon: Undo2, onSelect: () => setRefunding(p) },
        ]

  return (
    <>
      <div className="flex flex-wrap items-center gap-2 border-b border-slate-100 px-4 py-4 sm:px-6" role="group" aria-label={t('cash.columns.status')}>
        {STATUSES.map(s => (
          <FilterChip key={s || 'all'} active={f.values.status === s} onClick={() => f.set('status', s)}>
            {t(`cash.filter.${s || 'all'}`)}
          </FilterChip>
        ))}
      </div>
      <div className="flex-1">
        <DataTable
          data={query.data ? page.items : undefined}
          columns={columns}
          rowKey={p => p.id}
          rowLabel={p => p.receiptNo}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: t('cash.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          actions={center?.status === 'active' ? actions : undefined}
        />
      </div>
      {page.total > 0 && <Pager page={page.page} total={page.total} onPage={f.setPage} />}
      {center && <RefundDialog payment={refunding} centerId={center.id} onClose={() => setRefunding(null)} />}
    </>
  )
}
