/* Карточка счёта (PLT-BIL-050): плательщик, сумма и сроки, баланс на платформе и хватает ли его, способ оплаты, документ,
   основание и история событий. Кнопки — те же действия, что в строке реестра. */
import { skipToken } from '@reduxjs/toolkit/query'
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { QueryError } from '@/global/components/QueryError'
import { Button } from '@/components/ui/button'
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle } from '@/components/ui/sheet'
import { useGetInvoiceQuery } from '@/features/billing/api/billingApi'
import type { InvoiceDto } from '@/features/billing/api/types'
import { formatDateTime, formatDay, formatMoney } from '@/lib/format'
import { cn } from '@/lib/utils'
import { StatusCell } from './cells'

type Props = {
  invoiceId: string | null
  onClose: () => void
  onConfirm: (i: InvoiceDto) => void
  onPayFromBalance: (i: InvoiceDto) => void
  onCancel: (i: InvoiceDto) => void
  onRemind: (i: InvoiceDto) => void
  onCopyLink: (link: string) => void
}

function Row({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="grid grid-cols-[8rem_1fr] gap-3 text-xs">
      <dt className="text-slate-500">{label}</dt>
      <dd className="min-w-0 text-slate-800">{children}</dd>
    </div>
  )
}

export function InvoiceSheet({ invoiceId, onClose, onConfirm, onPayFromBalance, onCancel, onRemind, onCopyLink }: Props) {
  const { t } = useTranslation()
  const { data, error, refetch } = useGetInvoiceQuery(invoiceId ?? skipToken)
  const i = data && data.id === invoiceId ? data : undefined

  return (
    <Sheet open={invoiceId !== null} onOpenChange={open => !open && onClose()}>
      <SheetContent className="gap-0 data-[side=right]:w-full data-[side=right]:sm:max-w-lg">
        <SheetHeader className="border-b border-slate-100 px-6 py-4">
          <SheetTitle className="text-base font-extrabold text-heading">{t('invoices.sheet.title', { id: invoiceId ?? '' })}</SheetTitle>
          <SheetDescription>{i?.centerName ?? ' '}</SheetDescription>
        </SheetHeader>
        <div className="flex flex-1 touch-pan-y flex-col gap-5 overflow-x-hidden overflow-y-auto overscroll-contain p-6 pb-[max(1.5rem,calc(env(safe-area-inset-bottom)+1rem))]">
          {error && !i ? (
            <QueryError error={error} onRetry={() => refetch()} />
          ) : !i ? (
            <div className="h-64 animate-pulse rounded-xl bg-slate-100" />
          ) : (
            <>
              <div className="flex items-center justify-between gap-3">
                <span className="text-2xl font-extrabold text-heading tabular-nums">{formatMoney(i.amount)}</span>
                <StatusCell i={i} />
              </div>
              <dl className="flex flex-col gap-2.5">
                {i.center && (
                  <Row label={t('invoices.sheet.payer')}>
                    <div className="font-semibold">{i.center.name}</div>
                    <div className="text-[11px] text-slate-500">{t('invoices.sheet.payerMeta', { city: i.center.city, owner: i.center.owner, phone: i.center.phone })}</div>
                  </Row>
                )}
                <Row label={t('invoices.sheet.purpose')}>{i.purpose}</Row>
                <Row label={t('invoices.sheet.issued')}>{formatDay(i.issuedAt)}</Row>
                {i.dueAt && <Row label={t('invoices.sheet.due')}>{formatDay(i.dueAt)}</Row>}
                {i.paidAt && <Row label={t('invoices.sheet.paid')}>{formatDay(i.paidAt)}</Row>}
                {i.method && <Row label={t('invoices.sheet.method')}>{i.method}</Row>}
                {i.reference && <Row label={t('invoices.sheet.reference')}>{i.reference}</Row>}
                {i.reason && <Row label={t('invoices.sheet.reason')}>{i.reason}</Row>}
                {i.fromBalance && (
                  <Row label={t('invoices.sheet.balance')}>
                    {t('invoices.sheet.balanceValue', { balance: formatMoney(i.fromBalance.balance), available: formatMoney(i.fromBalance.available) })}
                    <div className={cn('text-[11px]', i.fromBalance.possible ? 'text-emerald-600' : 'text-rose-600')}>
                      {i.fromBalance.possible ? t('invoices.sheet.balanceEnough') : t('invoices.sheet.balanceShort')}
                    </div>
                  </Row>
                )}
              </dl>

              {i.status === 'pending' && (
                <div className="flex flex-wrap gap-2">
                  <Button onClick={() => onConfirm(i)}>{t('invoices.confirm')}</Button>
                  {i.fromBalance?.possible && (
                    <Button variant="outline" onClick={() => onPayFromBalance(i)}>
                      {t('invoices.payFromBalance')}
                    </Button>
                  )}
                  <Button variant="outline" onClick={() => onRemind(i)}>
                    {t('invoices.remind')}
                  </Button>
                  {i.payLink && (
                    <Button variant="outline" onClick={() => onCopyLink(i.payLink!)}>
                      {t('invoices.copyLink')}
                    </Button>
                  )}
                  <Button variant="outline" className="text-rose-600" onClick={() => onCancel(i)}>
                    {t('invoices.cancel')}
                  </Button>
                </div>
              )}

              <section aria-labelledby="invoice-history" className="flex flex-col gap-2">
                <h3 id="invoice-history" className="text-[11px] font-bold tracking-wider text-slate-400 uppercase">
                  {t('invoices.sheet.history')}
                </h3>
                {i.events?.length ? (
                  <ol className="flex flex-col gap-2.5 border-l border-slate-200 pl-4">
                    {i.events.map((e, k) => (
                      <li key={k} className="text-xs">
                        <div className="text-slate-800">{e.text}</div>
                        <div className="text-[11px] text-slate-400">
                          {formatDateTime(e.at)} · {t('invoices.sheet.eventBy', { name: e.actorName, role: e.actorRole })}
                        </div>
                      </li>
                    ))}
                  </ol>
                ) : (
                  <p className="text-xs text-slate-400">{t('invoices.sheet.historyEmpty')}</p>
                )}
              </section>
            </>
          )}
        </div>
      </SheetContent>
    </Sheet>
  )
}
