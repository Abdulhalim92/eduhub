/* Открытые счета: назначение, номер, тип, срок, сумма и «Оплатить онлайн». Последствия оплаты показываются до подтверждения
   (деньги и тариф — необратимо). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Panel } from '@/components/Panel'
import { StatusBadge } from '@/components/StatusBadge'
import {
  AlertDialog,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from '@/components/ui/alert-dialog'
import { Button } from '@/components/ui/button'
import type { InvoiceDto } from '@/features/billing/api/types'
import { formatDay, formatMoney } from '@/lib/format'
import { usePayInvoiceOnlineMutation } from '../api/balanceApi'

export function Invoices({ centerId, items, canPay }: { centerId: number; items: InvoiceDto[]; canPay: boolean }) {
  const { t } = useTranslation()
  const [paying, setPaying] = useState<InvoiceDto | null>(null)
  const [pay, { isLoading }] = usePayInvoiceOnlineMutation()

  const confirm = async () => {
    if (!paying) return
    try {
      await pay({ centerId, id: paying.id }).unwrap()
      toast.success(t('balance.invoices.paid', { purpose: paying.purpose }))
      setPaying(null)
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <Panel className="flex flex-col gap-1 p-5 sm:p-6" aria-labelledby="invoices-title">
      <div className="flex items-center justify-between">
        <h2 id="invoices-title" className="text-sm font-bold text-heading">
          {t('balance.invoices.title')}
        </h2>
        <span className="text-xs text-slate-500">{items.length}</span>
      </div>
      {items.length === 0 ? (
        <p className="py-8 text-center text-xs text-slate-500">{t('balance.invoices.empty')}</p>
      ) : (
        <ul className="divide-y divide-slate-100">
          {items.map(i => (
            <li key={i.id} className="flex flex-wrap items-center justify-between gap-3 py-3.5" aria-label={i.purpose}>
              <div className="min-w-0">
                <div className="text-xs font-bold text-heading">{i.purpose}</div>
                <div className="mt-0.5 text-[11px] text-slate-400">
                  {i.id} · {t(`invoices.kinds.${i.kind}`)} · {t('balance.invoices.issued', { date: formatDay(i.issuedAt) })}
                </div>
              </div>
              <div className="flex flex-wrap items-center gap-3">
                {i.dueAt &&
                  (i.overdue ? (
                    <StatusBadge tone="rose">{t('finance.due.overdue', { count: i.daysOverdue })}</StatusBadge>
                  ) : (
                    <StatusBadge tone="slate">{t('balance.invoices.due', { date: formatDay(i.dueAt) })}</StatusBadge>
                  ))}
                <span className="text-sm font-extrabold text-heading tabular-nums">{formatMoney(i.amount)}</span>
                {canPay && (
                  <Button size="sm" onClick={() => setPaying(i)}>
                    {t('balance.invoices.pay')}
                  </Button>
                )}
              </div>
            </li>
          ))}
        </ul>
      )}
      <p className="mt-2 text-[11px] text-slate-400">{t('balance.invoices.note')}</p>
      <AlertDialog open={!!paying} onOpenChange={o => !o && !isLoading && setPaying(null)}>
        <AlertDialogContent className="[--dialog-p:--spacing(6)]">
          <AlertDialogHeader>
            <AlertDialogTitle>{t('balance.invoices.confirmTitle', { id: paying?.id ?? '' })}</AlertDialogTitle>
            <AlertDialogDescription>
              {paying && t('balance.invoices.confirmText', { purpose: paying.purpose, amount: formatMoney(paying.amount), effect: t(`balance.effect.${paying.kind}`, { defaultValue: '' }) })}
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel disabled={isLoading}>{t('common.cancel')}</AlertDialogCancel>
            <Button onClick={confirm} disabled={isLoading}>
              {isLoading ? t('balance.invoices.paying') : t('balance.invoices.payAmount', { amount: paying ? formatMoney(paying.amount) : '' })}
            </Button>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </Panel>
  )
}
