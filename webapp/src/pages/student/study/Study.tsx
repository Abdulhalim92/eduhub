/* «Учёба» ученика (LRN-PRN-030): расписание на неделю и программа курса. Вкладка и неделя — в адресе (?tab=materials, ?week=YYYY-MM-DD). */
import { useTranslation } from 'react-i18next'
import { Segmented } from '@/global/components/Segmented'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { Materials } from './components/Materials'
import { ScheduleWeek } from './components/ScheduleWeek'

const TABS = ['schedule', 'materials'] as const
type Tab = (typeof TABS)[number]

export function Study() {
  const { t } = useTranslation()
  const filters = useUrlFilters({ tab: 'schedule', week: '' }, { tab: TABS, week: v => /^\d{4}-\d{2}-\d{2}$/.test(v) })
  const tab = filters.values.tab as Tab

  return (
    <div className="flex flex-col gap-4">
      <Segmented<Tab>
        label={t('student.study.tabs')}
        value={tab}
        onChange={v => filters.set('tab', v)}
        options={[
          { value: 'schedule', label: t('student.study.schedule') },
          { value: 'materials', label: t('student.study.materials') },
        ]}
      />
      {tab === 'schedule' ? <ScheduleWeek week={filters.values.week} onWeek={w => filters.set('week', w)} /> : <Materials />}
    </div>
  )
}
