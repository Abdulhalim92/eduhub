/* Итоги недели: занятий и групп. */
import { useTranslation } from 'react-i18next'
import { useSchedule, type ScheduleFilters } from './use-schedule-filters'

export function Header({ filters }: { filters: ScheduleFilters }) {
  const { t } = useTranslation()
  const totals = useSchedule(filters).data?.totals
  if (!totals) return null
  return <p className="text-xs text-slate-500">{t('schedule.totals', { lessons: totals.lessons, groups: totals.groups })}</p>
}
