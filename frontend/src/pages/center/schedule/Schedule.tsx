/* «Расписание» (CTR-SCH-010): занятия активных групп по дням недели. Дни и время меняются в карточке группы; архивные группы не показываются. */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Week } from './components/Week'
import { Filters } from './Filters'
import { Header } from './Header'
import { useSchedule, useScheduleFilters } from './use-schedule-filters'

export function Schedule() {
  const { t } = useTranslation()
  const filters = useScheduleFilters()
  const { data, error, refetch } = useSchedule(filters)
  return (
    <Page title={t('schedule.title')} subtitle={t('schedule.subtitle')} actions={<Header filters={filters} />}>
      <Filters filters={filters} />
      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !data ? (
        <div className="h-64 animate-pulse rounded-2xl bg-slate-100" aria-busy />
      ) : data.totals.lessons === 0 ? (
        <Panel className="py-14 text-center text-xs text-slate-500">{filters.isFiltered() ? t('schedule.emptyFiltered') : t('schedule.empty')}</Panel>
      ) : (
        <Week days={data.days} />
      )}
    </Page>
  )
}
