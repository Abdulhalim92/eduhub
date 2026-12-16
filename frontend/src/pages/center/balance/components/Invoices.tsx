/* Открытые счета: назначение, номер, тип, срок, сумма; оплата онлайн картой или списанием с баланса на платформе (CTR-STL-010).
   Сумма и последствие оплаты показываются до подтверждения (деньги и тариф — необратимо). Можно ли списать с баланса — из DTO (fromBalance). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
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
import { usePayInvoiceFromBalanceMutation, usePayInvoiceOnlineMutation } from '../api/balanceApi'

type Via = 'online' | 'balance'

export function Invoices({ centerId, items }: { centerId: number; items: InvoiceDto[] }) {
  const { t } = useTranslation()
  const [paying, setPaying] = useState<{ inv: InvoiceDto; via: Via } | null>(null)
  const [payOnline, online] = usePayInvoiceOnlineMutation()
  const [payFromBalance, balance] = usePayInvoiceFromBalanceMutation()
  const busy = online.isLoading || balance.isLoading

  const confirm = async () => {
    if (!paying) return
    const { inv, via } = paying
    try {
      await (via === 'online' ? payOnline : payFromBalance)({ centerId, id: inv.id }).unwrap()
      toast.success(t('balance.invoices.paid', { purpose: inv.purpose }))
      setPaying(null)
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  const fb = paying?.inv.fromBalance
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
                {i.fromBalance && !i.fromBalance.possible && <div className="mt-0.5 text-[11px] text-slate-500">{t('balance.invoices.notEnough')}</div>}
              </div>
              <div className="flex flex-wrap items-center gap-3">
                {i.dueAt &&
                  (i.overdue ? (
                    <StatusBadge tone="rose">{t('finance.due.overdue', { count: i.daysOverdue })}</StatusBadge>
                  ) : (
                    <StatusBadge tone="slate">{t('balance.invoices.due', { date: formatDay(i.dueAt) })}</StatusBadge>
                  ))}
                <span className="text-sm font-extrabold text-heading tabular-nums">{formatMoney(i.amount)}</span>
                <Button size="sm" variant="outline" disabled={!i.fromBalance?.possible} onClick={() => setPaying({ inv: i, via: 'balance' })}>
                  {t('balance.invoices.payBalance')}
                </Button>
                <Button size="sm" onClick={() => setPaying({ inv: i, via: 'online' })}>
                  {t('balance.invoices.pay')}
                </Button>
              </div>
            </li>
          ))}
        </ul>
      )}
      <p className="mt-2 text-[11px] text-slate-400">{t('balance.invoices.note')}</p>
      <AlertDialog open={!!paying} onOpenChange={o => !o && !busy && setPaying(null)}>
        <AlertDialogContent className="[--dialog-p:--spacing(6)]">
          {paying && (
            <>
              <AlertDialogHeader>
                <AlertDialogTitle>{t('balance.invoices.confirmTitle', { id: paying.inv.id })}</AlertDialogTitle>
                <AlertDialogDescription asChild>
                  <div className="flex flex-col gap-2 text-xs">
                    <p>
                      {t(paying.via === 'online' ? 'balance.invoices.confirmOnline' : 'balance.invoices.confirmBalance', {
                        purpose: paying.inv.purpose,
                        amount: formatMoney(paying.inv.amount),
                      })}
                    </p>
                    {paying.via === 'balance' && fb && <p>{t('finance.payConfirm.after', { before: formatMoney(fb.balance), after: formatMoney(fb.after) })}</p>}
                    <p>
                      {t(`balance.effect.${paying.inv.kind}`, { defaultValue: '' })} {t('balance.invoices.final')}
                    </p>
                  </div>
                </AlertDialogDescription>
              </AlertDialogHeader>
              <AlertDialogFooter>
                <AlertDialogCancel disabled={busy}>{t('common.cancel')}</AlertDialogCancel>
                {/* не AlertDialogAction: он закрывает диалог сразу, а нужно дождаться ответа сервера */}
                <Button onClick={confirm} disabled={busy}>
                  {busy ? t('balance.invoices.paying') : t('balance.invoices.payAmount', { amount: formatMoney(paying.inv.amount) })}
                </Button>
              </AlertDialogFooter>
            </>
          )}
        </AlertDialogContent>
      </AlertDialog>
    </Panel>
  )
}
