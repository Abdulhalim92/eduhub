/* Ячейки истории продаж: остаток с индикатором («Заканчиваются» при ≤ 10 % — признак low с сервера), статус. */
import { useTranslation } from 'react-i18next'
import { ProgressBar } from '@/global/components/ProgressBar'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { SmsSale } from '@/features/sms/api/types'
import { formatNumber } from '@/lib/format'

export function SaleCenter({ s }: { s: SmsSale }) {
  return (
    <>
      <div className="font-semibold text-heading">{s.center}</div>
      <div className="text-[11px] text-slate-400 tabular-nums">{s.id}</div>
    </>
  )
}

export function Remaining({ s }: { s: SmsSale }) {
  const { t } = useTranslation()
  return (
    <div className="w-36">
      <div className="flex items-center justify-between gap-2 text-xs tabular-nums">
        <span>
          {formatNumber(s.remaining)} / {formatNumber(s.sms)}
        </span>
        {s.low && <StatusBadge tone="rose">{t('smsBilling.low')}</StatusBadge>}
      </div>
      <ProgressBar pct={100 - s.usedPct} barClassName={s.low ? 'bg-rose-500' : 'bg-brand'} />
    </div>
  )
}

export function SaleStatus({ s }: { s: SmsSale }) {
  const { t } = useTranslation()
  return (
    <div className="flex flex-col items-start gap-1">
      <StatusBadge tone={s.status === 'paid' ? 'emerald' : 'indigo'}>{t(`smsBilling.status.${s.status}`)}</StatusBadge>
      {s.status === 'bonus' && s.reason && <span className="text-[11px] text-slate-400">{s.reason}</span>}
    </div>
  )
}
