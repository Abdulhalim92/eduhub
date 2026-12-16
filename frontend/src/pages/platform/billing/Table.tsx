/* Реестр счетов (PLT-BIL-050). Главное действие открытого счёта — «Подтвердить оплату»; в меню — подробности, списание с баланса,
   напоминание, ссылка на оплату, отмена. Галочки выбирают только ожидающие оплаты счета — для массового напоминания (PLT-BIL-060). */
import { BellRing, CircleX, Eye, Link2, Wallet } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import type { RowAction } from '@/global/components/RowActions'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { Button } from '@/components/ui/button'
import { CancelInvoiceDialog } from '@/features/billing/CancelInvoiceDialog'
import { PaymentConfirmDialog } from '@/features/billing/PaymentConfirmDialog'
import type { InvoiceDto } from '@/features/billing/api/types'
import { PayFromBalanceConfirm } from '@/features/finance/PayFromBalanceConfirm'
import { formatMoney } from '@/lib/format'
import { useRemindInvoicesMutation } from './api/invoicesApi'
import { AmountCell, InvoiceCell, PaymentCell, PurposeCell, StatusCell } from './components/cells'
import { InvoiceSheet } from './components/InvoiceSheet'
import { useInvoices, type BillingFilters } from './use-billing-filters'

export function Table({ filters: f }: { filters: BillingFilters }) {
  const { t } = useTranslation()
  const { query, page } = useInvoices(f)
  const data = query.data
  const [remindInvoices, { isLoading: reminding }] = useRemindInvoicesMutation()
  const [selected, setSelected] = useState<Set<string | number>>(new Set())
  // открытые окна: карточка счёта, подтверждение оплаты, списание с баланса, отмена
  const [openId, setOpenId] = useState<string | null>(null)
  const [confirmId, setConfirmId] = useState<string | null>(null)
  const [payInvoice, setPayInvoice] = useState<InvoiceDto | null>(null)
  const [cancelInvoice, setCancelInvoice] = useState<InvoiceDto | null>(null)

  const remind = (ids: string[]) =>
    remindInvoices(ids)
      .unwrap()
      .then(
        r => {
          toast.success(r.skipped ? t('invoices.remindedSkipped', { sent: r.sent, skipped: r.skipped }) : t('invoices.reminded', { sent: r.sent }))
          setSelected(new Set())
        },
        e => toast.error(errorMessage(e, t('common.saveError'))),
      )
  const copyLink = async (link: string) => {
    try {
      await navigator.clipboard.writeText(link)
      toast.success(t('invoices.linkCopied'))
    } catch {
      toast(t('invoices.linkManual', { value: link }))
    }
  }

  const columns: Column<InvoiceDto>[] = [
    { key: 'invoice', header: t('invoices.columns.invoice'), card: 'title', className: 'min-w-40 whitespace-normal!', cell: i => <InvoiceCell i={i} /> },
    { key: 'purpose', header: t('invoices.columns.purpose'), className: 'max-w-64 whitespace-normal!', cell: i => <PurposeCell i={i} /> },
    { key: 'amount', header: t('invoices.columns.amount'), align: 'right', cell: i => <AmountCell i={i} /> },
    { key: 'status', header: t('invoices.columns.status'), cell: i => <StatusCell i={i} /> },
    { key: 'payment', header: t('invoices.columns.payment'), className: 'max-w-48 whitespace-normal!', cell: i => <PaymentCell i={i} /> },
  ]

  const actions = (i: InvoiceDto): RowAction[] => {
    const open = i.status === 'pending'
    const items: RowAction[] = [{ label: t('invoices.details'), hint: t('invoices.detailsHint'), icon: Eye, onSelect: () => setOpenId(i.id) }]
    if (!open) return items
    if (i.fromBalance)
      items.push({
        label: t('invoices.payFromBalance'),
        hint: i.fromBalance.possible ? t('invoices.payFromBalanceHint', { value: formatMoney(i.fromBalance.available) }) : t('invoices.payFromBalanceNo', { value: formatMoney(i.fromBalance.available) }),
        icon: Wallet,
        disabled: !i.fromBalance.possible,
        onSelect: () => setPayInvoice(i),
      })
    items.push({ label: t('invoices.remind'), hint: t('invoices.remindHint'), icon: BellRing, onSelect: () => remind([i.id]) })
    if (i.payLink) items.push({ label: t('invoices.copyLink'), hint: t('invoices.copyLinkHint'), icon: Link2, onSelect: () => copyLink(i.payLink!) })
    items.push({ label: t('invoices.cancel'), hint: t('invoices.cancelHint'), icon: CircleX, onSelect: () => setCancelInvoice(i) })
    return items
  }

  return (
    <>
      {selected.size > 0 && (
        <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-100 bg-brand-light/40 px-4 py-2.5 text-xs sm:px-6">
          <span className="font-semibold text-heading">{t('invoices.selected', { count: selected.size })}</span>
          <div className="flex flex-wrap gap-2">
            <Button size="sm" variant="outline" onClick={() => setSelected(new Set())}>
              {t('invoices.clearSelection')}
            </Button>
            <Button size="sm" disabled={reminding} onClick={() => remind([...selected].map(String))}>
              {t('invoices.remindSelected', { count: selected.size })}
            </Button>
          </div>
        </div>
      )}
      <div className="flex-1">
        <DataTable
          data={data ? page.items : undefined}
          columns={columns}
          rowKey={i => i.id}
          rowLabel={i => i.id}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: t('invoices.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          primaryAction={i =>
            i.status === 'pending' ? (
              <Button size="sm" onClick={() => setConfirmId(i.id)}>
                {t('invoices.confirm')}
              </Button>
            ) : null
          }
          actions={actions}
          onRowClick={i => setOpenId(i.id)}
          refreshing={isShowingPrevious(query)}
          selection={{
            selected,
            onChange: setSelected,
            canSelect: i => i.status === 'pending',
            label: i => t('invoices.select', { id: i.id }),
            allLabel: t('invoices.selectAll'),
          }}
        />
      </div>
      {data && page.total > 0 && <Pager page={page.page} total={page.total} onPage={f.setPage} />}

      <InvoiceSheet
        invoiceId={openId}
        onClose={() => setOpenId(null)}
        onConfirm={i => setConfirmId(i.id)}
        onPayFromBalance={setPayInvoice}
        onCancel={setCancelInvoice}
      />
      <PaymentConfirmDialog invoiceId={confirmId} onClose={() => setConfirmId(null)} />
      <PayFromBalanceConfirm invoice={payInvoice} onClose={() => setPayInvoice(null)} />
      <CancelInvoiceDialog invoice={cancelInvoice} onClose={() => setCancelInvoice(null)} />
    </>
  )
}
