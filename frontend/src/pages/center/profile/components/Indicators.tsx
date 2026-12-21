/* Показатели: ученики, сотрудники и филиалы (из лимита тарифа), остаток SMS. Плитка ведёт в свой раздел кабинета. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import type { CenterDto } from '@/features/centers/api/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { cabinetHref } from '@/features/cabinet/cabinet-href'
import { formatNumber } from '@/lib/format'
import type { ProfileUsage } from '../api/types'

export function Indicators({ c, students, usage }: { c: CenterDto; students: number; usage: ProfileUsage[] }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  const of = (key: ProfileUsage['key']) => usage.find(u => u.key === key)
  const staff = of('staff')
  const branches = of('branches')
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      <StatTile to={cabinetHref(search, '/center/users')} label={t('profile.kpi.students')} value={formatNumber(students)} sub={t('profile.kpi.studentsSub')} />
      <StatTile to={cabinetHref(search, '/center/staff')} label={t('profile.kpi.staff')} value={formatNumber(staff?.used ?? 0)} sub={t('profile.kpi.limit', { limit: formatNumber(staff?.limit ?? 0) })} />
      <StatTile to={cabinetHref(search, '/center/branches')} label={t('profile.kpi.branches')} value={formatNumber(branches?.used ?? 0)} sub={t('profile.kpi.limit', { limit: formatNumber(branches?.limit ?? 0) })} />
      <StatTile to={cabinetHref(search, '/center/balance')} label={t('profile.kpi.sms')} value={formatNumber(c.smsBalance)} sub={t('profile.kpi.smsSub')} />
    </div>
  )
}
