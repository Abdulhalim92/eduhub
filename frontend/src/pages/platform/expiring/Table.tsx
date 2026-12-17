/* Таблица «Истекающих подписок» (PLT-DSH-030). Главная кнопка — «Выставить счёт», а если счёт уже есть — «Подтвердить оплату»
   (после оплаты центр уходит из списка). В меню — напоминание, финансы, смена тарифа. */
import { Bell } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import type { RowAction } from '@/global/components/RowActions'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { Button } from '@/components/ui/button'
import type { CenterDto } from '@/features/centers/api/types'
import { compact, useCenterActions } from '@/features/centers/use-center-actions'
import { formatMoney } from '@/lib/format'
import { useIssueRenewalInvoiceMutation, useRemindCentersMutation } from './api/expiringApi'
import { CenterInfo, ExpiresInfo, WorkInfo } from './components/cells'
import { useExpiringList, type ExpiringFilters } from './use-expiring-filters'

export function Table({ filters: f }: { filters: ExpiringFilters }) {
  const { t } = useTranslation()
  const { query, page } = useExpiringList(f)
  const data = query.data
  const actions = useCenterActions()
  const [remindCenters] = useRemindCentersMutation()
  const [issueRenewalInvoice, issue] = useIssueRenewalInvoiceMutation()
  const issuingId = issue.isLoading ? issue.originalArgs : undefined
  const fail = (e: unknown) => toast.error(errorMessage(e, t('common.saveError')))
  const listFiltered = f.isFiltered(['plan', 'inv'])

  const remindOne = (c: CenterDto) =>
    remindCenters([c.id])
      .unwrap()
      .then(() => toast.success(t('expiring.remindDone', { name: c.name })), fail)
  const issueInvoice = (c: CenterDto) =>
    issueRenewalInvoice(c.id)
      .unwrap()
      .then(r => toast.success(t('expiring.issued', { id: r.invoice ?? '', name: c.name, amount: formatMoney(c.monthlyPrice) })), fail)

  const columns: Column<CenterDto>[] = [
    { key: 'center', header: t('expiring.columns.center'), card: 'title', className: 'min-w-40 whitespace-normal!', cell: c => <CenterInfo c={c} /> },
    { key: 'plan', header: t('expiring.columns.plan'), cell: c => <span className="font-medium text-slate-800">{c.plan}</span> },
    { key: 'expires', header: t('expiring.columns.expires'), cell: c => <ExpiresInfo c={c} /> },
    { key: 'amount', header: t('expiring.columns.amount'), align: 'right', cell: c => <span className="font-semibold text-heading tabular-nums">{formatMoney(c.monthlyPrice)}</span> },
    { key: 'work', header: t('expiring.columns.work'), className: 'max-w-56 whitespace-normal!', cell: c => <WorkInfo c={c} /> },
  ]

  const primary = (c: CenterDto) =>
    c.invoice ? (
      <Button size="sm" onClick={() => actions.confirmPayment(c.invoice)}>
        {t('expiring.confirmPayment')}
      </Button>
    ) : (
      <Button size="sm" variant="outline" onClick={() => issueInvoice(c)} disabled={issuingId === c.id}>
        {issuingId === c.id ? t('expiring.issuing') : t('expiring.issueInvoice')}
      </Button>
    )
  const menu = (c: CenterDto): RowAction[] =>
    compact([
      { label: t('expiring.remind'), hint: c.reminded ? t('expiring.remindedHint') : t('expiring.remindHint'), icon: Bell, disabled: c.reminded, onSelect: () => remindOne(c) },
      actions.item.finance(c),
      actions.item.planChange(c),
    ])

  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data ? page.items : undefined}
          columns={columns}
          rowKey={c => c.id}
          rowLabel={c => c.name}
          error={query.error}
          onRetry={query.refetch}
          empty={listFiltered ? { text: t('expiring.emptyFiltered'), onReset: () => f.reset(['plan', 'inv']) } : { text: t('expiring.emptyWindow') }}
          primaryAction={primary}
          actions={menu}
          refreshing={isShowingPrevious(query)}
        />
      </div>
      {data && page.total > 0 && (
        <Pager
          page={page.page}
          total={page.total}
          note={listFiltered ? t('expiring.totalInWindow', { count: data.items.length }) : undefined}
          onPage={f.setPage}
        />
      )}
      {actions.ui}
    </>
  )
}
