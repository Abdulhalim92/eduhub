/* Ячейки реестра счетов: одно и то же содержимое в таблице и в карточке. «Просрочен» — признак открытого счёта (BR-003). */
import { useTranslation } from 'react-i18next'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import type { InvoiceDto, InvoiceStatus } from '@/features/billing/api/types'
import { formatDay, formatMoney } from '@/lib/format'

const STATUS_TONE: Record<InvoiceStatus, BadgeTone> = { pending: 'amber', paid: 'emerald', cancelled: 'slate', trial: 'indigo' }

export function InvoiceCell({ i }: { i: InvoiceDto }) {
  return (
    <>
      <div className="font-semibold text-heading">{i.centerName}</div>
      <div className="text-[11px] text-slate-400 tabular-nums">{i.id}</div>
    </>
  )
}

export function PurposeCell({ i }: { i: InvoiceDto }) {
  const { t } = useTranslation()
  return (
    <>
      <div className="text-slate-700">{i.purpose}</div>
      <div className="text-[11px] text-slate-400">{t(`invoices.kinds.${i.kind}`)}</div>
    </>
  )
}

export function AmountCell({ i }: { i: InvoiceDto }) {
  return <span className="font-semibold text-heading tabular-nums">{formatMoney(i.amount)}</span>
}

export function StatusCell({ i }: { i: InvoiceDto }) {
  const { t } = useTranslation()
  return (
    <div className="flex flex-col items-start gap-1">
      <StatusBadge tone={i.overdue ? 'rose' : STATUS_TONE[i.status]}>
        {i.overdue ? t('invoices.overdue', { count: i.daysOverdue }) : t(`invoices.status.${i.status}`)}
      </StatusBadge>
      {i.deferred && i.status === 'pending' && <span className="text-[11px] text-amber-700">{t('invoices.deferred')}</span>}
    </div>
  )
}

/** Оплата: у открытого счёта — срок, у оплаченного — способ, документ и дата, у отменённого — причина. */
export function PaymentCell({ i }: { i: InvoiceDto }) {
  const { t } = useTranslation()
  if (i.status === 'pending') return <span className="text-[11px] text-slate-500">{i.dueAt ? t('invoices.dueBy', { date: formatDay(i.dueAt) }) : '—'}</span>
  if (i.status === 'paid')
    return (
      <>
        <div className="text-slate-700">{i.method ?? '—'}</div>
        <div className="text-[11px] text-slate-400">
          {[i.reference, i.paidAt ? t('invoices.paidOn', { date: formatDay(i.paidAt) }) : ''].filter(Boolean).join(' · ')}
        </div>
      </>
    )
  return <span className="text-[11px] text-slate-400">{i.reason || '—'}</span>
}
