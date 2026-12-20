/* Ячейки реестра центров: одно и то же содержимое в таблице и в карточке на узком экране.
   В реестре — только главное (центр, тариф, сотрудники, баланс, здоровье); подробности — на странице центра. */
import { useTranslation } from 'react-i18next'
import { ProgressBar } from '@/global/components/ProgressBar'
import type { CenterDto } from '@/features/centers/api/types'
import { centerHealth, healthDot } from '@/features/centers/health'
import { formatMoney } from '@/lib/format'
import { cn } from '@/lib/utils'

export function NameInfo({ c }: { c: CenterDto }) {
  return (
    <>
      <div className="text-[13px] font-semibold text-heading">{c.name}</div>
      <div className="text-[11px] text-slate-400">{c.city}</div>
    </>
  )
}

export function PlanTag({ plan }: { plan: string }) {
  return <span className="inline-flex rounded-lg border border-slate-200 bg-slate-50 px-2 py-0.5 text-[11px] font-semibold text-slate-700">{plan}</span>
}

export function StaffInfo({ c }: { c: CenterDto }) {
  const [used, limit] = c.staff
  return (
    <>
      <div className="text-xs font-semibold text-heading tabular-nums">
        {used}
        <span className="font-medium text-slate-400">/{limit}</span>
      </div>
      <ProgressBar pct={c.staffPct} className="w-24" barClassName={c.staffPct >= 100 ? 'bg-rose-500' : c.staffPct >= 80 ? 'bg-amber-500' : 'bg-brand'} />
    </>
  )
}

export function BalanceInfo({ c }: { c: CenterDto }) {
  return <span className={cn('text-xs font-semibold tabular-nums', c.balance < 0 ? 'text-rose-600' : 'text-heading')}>{formatMoney(c.balance)}</span>
}

export function HealthInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  const h = centerHealth(t, c)
  return (
    <div className="flex items-start gap-2">
      <span className={cn('mt-1.5 size-2 shrink-0 rounded-full', healthDot[h.tone])} aria-hidden />
      <div className="min-w-0">
        <div className="text-xs font-semibold text-heading">{h.label}</div>
        {h.sub && <div className="text-[11px] text-slate-400">{h.sub}</div>}
      </div>
    </div>
  )
}
