/* Показатели: ученики, сотрудники и лимит по тарифу, филиалы и лимит, остаток SMS. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import type { CenterDto } from '@/features/centers/api/types'
import { formatNumber } from '@/lib/format'
import type { ProfileUsage } from '../api/types'

export function Indicators({ c, students, usage }: { c: CenterDto; students: number; usage: ProfileUsage[] }) {
  const { t } = useTranslation()
  const of = (key: ProfileUsage['key']) => usage.find(u => u.key === key)
  const staff = of('staff')
  const branches = of('branches')
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      <StatTile label={t('profile.kpi.students')} value={formatNumber(students)} sub={t('profile.kpi.studentsSub')} />
      <StatTile label={t('profile.kpi.staff')} value={formatNumber(staff?.used ?? 0)} sub={t('profile.kpi.limit', { limit: formatNumber(staff?.limit ?? 0) })} />
      <StatTile label={t('profile.kpi.branches')} value={formatNumber(branches?.used ?? 0)} sub={t('profile.kpi.limit', { limit: formatNumber(branches?.limit ?? 0) })} />
      <StatTile label={t('profile.kpi.sms')} value={formatNumber(c.smsBalance)} sub={t('profile.kpi.smsSub')} />
    </div>
  )
}
