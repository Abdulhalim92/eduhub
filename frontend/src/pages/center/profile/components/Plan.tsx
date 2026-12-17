/* Тариф и лимиты: тариф и цена, срок подписки, три лимита с метками «У лимита» / «Лимит исчерпан» (BR-021), состав сотрудников по ролям. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { ProgressBar } from '@/global/components/ProgressBar'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { CenterDto } from '@/features/centers/api/types'
import { expiryLabel } from '@/features/centers/expiry-label'
import { formatMoney, formatNumber } from '@/lib/format'
import type { CenterProfileInfo, ProfileUsage } from '../api/types'

export function Plan({ c, usage, roles }: { c: CenterDto; usage: ProfileUsage[]; roles: CenterProfileInfo['staffRoles'] }) {
  const { t } = useTranslation()
  return (
    <Panel className="flex flex-col gap-4 p-5" aria-labelledby="plan-title">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 id="plan-title" className="text-sm font-bold text-heading">
          {t('profile.plan.title', { plan: c.plan })}
        </h2>
        <span className="text-xs text-slate-500">
          {c.monthlyPrice ? t('profile.plan.price', { price: formatMoney(c.monthlyPrice) }) : t('profile.plan.free')}
        </span>
      </div>
      <p className="text-xs text-slate-500">
        {t('profile.plan.expires', { value: c.expiresIn === null ? t('profile.plan.noExpiry') : expiryLabel(t, c.expiresIn) })}
      </p>
      <ul className="flex flex-col gap-3">
        {usage.map(u => (
          <li key={u.key} className="text-xs" aria-label={u.label}>
            <div className="flex items-center justify-between gap-2">
              <span className="font-medium text-heading">{u.label}</span>
              <span className="flex items-center gap-2 tabular-nums text-slate-600">
                {u.full ? <StatusBadge tone="rose">{t('profile.plan.full')}</StatusBadge> : u.near && <StatusBadge tone="amber">{t('profile.plan.near')}</StatusBadge>}
                {formatNumber(u.used)} / {formatNumber(u.limit)}
              </span>
            </div>
            <ProgressBar pct={u.pct} barClassName={u.full ? 'bg-rose-500' : u.near ? 'bg-amber-500' : 'bg-brand'} />
          </li>
        ))}
      </ul>
      <div className="border-t border-slate-100 pt-3">
        <h3 className="mb-2 text-xs font-semibold text-slate-500">{t('profile.plan.roles')}</h3>
        <ul className="flex flex-wrap gap-2">
          {roles.map(r => (
            <li key={r.key} className="rounded-full bg-slate-100 px-3 py-1 text-[11px] text-slate-600">
              {r.label}: <span className="font-semibold text-heading">{r.count}</span>
            </li>
          ))}
        </ul>
      </div>
    </Panel>
  )
}
