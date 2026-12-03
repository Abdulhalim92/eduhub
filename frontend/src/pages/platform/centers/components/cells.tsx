/* Ячейки реестра центров: одно и то же содержимое в таблице и в карточке на узком экране.
   Все признаки — из DTO (isExpiring, financeStatus, staffPct …): правила живут в api, экран их не пересчитывает. */
import { useTranslation } from 'react-i18next'
import { ProgressBar } from '@/components/ProgressBar'
import { StatusBadge } from '@/components/StatusBadge'
import type { CenterDto } from '@/features/centers/api/types'
import { CenterStatusBadge } from '@/features/centers/CenterStatusBadge'
import { expiryLabel } from '@/features/centers/expiry-label'
import { useLoginLabel } from '@/features/centers/use-login-label'
import { formatDay, formatMoney, formatNumber } from '@/lib/format'
import { cn } from '@/lib/utils'


export function NameInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  const loginLabel = useLoginLabel()
  const pc = c.pendingChange
  return (
    <>
      <div className="font-semibold text-heading">{c.name}</div>
      <div className="text-[11px] text-slate-400">{t('centers.row.cityOwner', { city: c.city, owner: c.owner })}</div>
      <div className="text-[11px] text-slate-400">{t('centers.row.login', { value: loginLabel(c) })}</div>
      {pc && (
        <div className={cn('mt-0.5 text-[11px]', pc.deferred && pc.overdue ? 'font-medium text-rose-600' : 'text-amber-600')}>
          {!pc.deferred
            ? t('centers.row.planPending', { plan: pc.planName })
            : pc.overdue
              ? t('centers.row.planOverdue')
              : t('centers.row.planDueBy', { date: pc.dueAt ? formatDay(pc.dueAt) : '—' })}
        </div>
      )}
    </>
  )
}

export function PlanInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  const branches = c.usage.find(u => u.key === 'branches')
  return (
    <>
      <div className="font-medium text-slate-800">
        {c.plan}
        {!c.monthlyPrice && <span className="font-normal text-slate-400"> {t('centers.row.free')}</span>}
      </div>
      {branches && <div className="text-[11px] text-slate-400 tabular-nums">{t('centers.row.branches', { used: branches.used, limit: branches.limit })}</div>}
    </>
  )
}

export function StaffInfo({ c }: { c: CenterDto }) {
  const [used, limit] = c.staff
  return (
    <>
      <div className={cn('font-medium tabular-nums', used >= limit ? 'text-amber-600' : 'text-slate-800')}>
        {used}/{limit}
      </div>
      <ProgressBar pct={c.staffPct} className="w-20" barClassName={c.staffPct >= 100 ? 'bg-rose-500' : c.staffPct >= 80 ? 'bg-amber-500' : 'bg-brand'} />
    </>
  )
}

export function SmsInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  return (
    <span className={cn('tabular-nums', c.smsBalance ? 'text-slate-800' : 'text-slate-400')}>
      {c.smsBalance ? t('common.count.pcs', { value: formatNumber(c.smsBalance) }) : t('centers.row.smsNone')}
    </span>
  )
}

export function BalanceInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  return (
    <>
      <div className={cn('font-semibold tabular-nums', c.balance < 0 ? 'text-rose-600' : 'text-heading')}>{formatMoney(c.balance)}</div>
      <div className="text-[11px] text-slate-400">{t('centers.row.available', { value: formatMoney(c.available) })}</div>
    </>
  )
}

export function OverdraftInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  const pct = c.overdraftPct ?? 0
  return (
    <>
      {!c.overdraftLimit ? (
        <div className="text-slate-400">{t('centers.row.overdraftNone')}</div>
      ) : !c.overdraftUsed ? (
        <>
          <div className="text-[11px] text-slate-500">{t('centers.row.overdraftLimit', { value: formatMoney(c.overdraftLimit) })}</div>
          <div className="text-[11px] text-slate-400">{t('centers.row.overdraftIdle')}</div>
        </>
      ) : (
        <>
          <div className={cn('text-[11px] font-semibold', pct >= 80 ? 'text-rose-600' : 'text-amber-600')}>
            {t('centers.row.overdraftUsed', { value: formatMoney(c.overdraftUsed) })}
          </div>
          <div className="text-[11px] text-slate-400">{t('centers.row.overdraftOf', { value: formatMoney(c.overdraftLimit) })}</div>
          <ProgressBar pct={pct} barClassName={pct >= 80 ? 'bg-rose-500' : 'bg-amber-500'} />
        </>
      )}
      {c.financeStatus !== 'ok' && (
        <div className="mt-1.5">
          <StatusBadge tone={c.financeStatus === 'critical' ? 'rose' : 'amber'} wrap>
            {c.financeStatus === 'critical' ? t('center.finance.critical') : t('center.finance.overdraft')}
          </StatusBadge>
        </div>
      )}
    </>
  )
}

export function StatusInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  return (
    <>
      <CenterStatusBadge center={c} />
      {c.isExpiring && c.expiresIn !== null && (
        <div className={cn('mt-1 text-[11px]', c.expiresIn <= 3 ? 'text-rose-600' : 'text-amber-600')}>
          {t('centers.row.subscription', { value: expiryLabel(t, c.expiresIn) })}
        </div>
      )}
    </>
  )
}
