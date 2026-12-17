/* Лимит сотрудников по тарифу: «14 из 100», метки «У лимита» / «Лимит исчерпан» (BR-021, BR-023), состав по ролям. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { ProgressBar } from '@/global/components/ProgressBar'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { StaffResponse } from '../api/types'

export function LimitCard({ data }: { data: StaffResponse }) {
  const { t } = useTranslation()
  const m = data.meta
  const full = m.used >= m.limit
  return (
    <Panel className="flex flex-wrap items-center gap-x-8 gap-y-4 p-5" aria-label={t('staff.limit.label')}>
      <div className="min-w-56">
        <div className="text-xs font-medium text-slate-500">{t('staff.limit.title', { plan: m.planName })}</div>
        <div className="mt-1 flex flex-wrap items-center gap-2 text-2xl font-extrabold text-heading">
          {t('staff.limit.used', { used: m.used, limit: m.limit })}
          {full ? <StatusBadge tone="rose">{t('profile.plan.full')}</StatusBadge> : m.nearLimit && <StatusBadge tone="amber">{t('profile.plan.near')}</StatusBadge>}
        </div>
      </div>
      <div className="min-w-56 flex-1">
        <ProgressBar pct={m.limit ? (m.used / m.limit) * 100 : 100} barClassName={full ? 'bg-rose-500' : m.nearLimit ? 'bg-amber-500' : 'bg-brand'} />
        <div className="mt-2 text-[11px] text-slate-500">
          {Object.entries(data.roles)
            .map(([k, label]) => t('staff.limit.role', { label, count: data.counts[k] ?? 0 }))
            .join(' · ')}
        </div>
      </div>
    </Panel>
  )
}
