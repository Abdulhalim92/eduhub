/* Плитки: ученики (и заблокированные), преподаватели, активные группы, филиалы. */
import { useTranslation } from 'react-i18next'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { cabinetHref } from '@/features/cabinet/cabinet-href'
import { StatTile } from '@/global/components/StatTile'
import { formatNumber } from '@/lib/format'
import type { DashboardKpis } from '../api/types'

export function Kpi({ k }: { k: DashboardKpis }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      <StatTile to={cabinetHref(search, '/center/users')} label={t('dashboard.kpi.students')} value={formatNumber(k.students)} sub={t('dashboard.kpi.blocked', { count: k.studentsBlocked })} />
      <StatTile to={cabinetHref(search, '/center/staff')} label={t('dashboard.kpi.teachers')} value={formatNumber(k.teachers)} sub={t('dashboard.kpi.teachersSub')} />
      <StatTile to={cabinetHref(search, '/center/groups')} label={t('dashboard.kpi.groups')} value={formatNumber(k.groupsActive)} sub={t('dashboard.kpi.groupsSub', { count: k.groupsTotal })} />
      <StatTile to={cabinetHref(search, '/center/branches')} label={t('dashboard.kpi.branches')} value={formatNumber(k.branches)} sub={t('dashboard.kpi.branchesSub', { count: k.branchesActive })} />
    </div>
  )
}
