/* «Аналитика» (CTR-COI-010): итоги и рейтинг учеников по баллам. Только просмотр: баллы начисляют преподаватели и автоправила (BR-030). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Tiles } from './components/Tiles'
import { Filters } from './Filters'
import { Table } from './Table'
import { useAnalyticsFilters } from './use-analytics-filters'

export function Analytics() {
  const { t } = useTranslation()
  const filters = useAnalyticsFilters()
  return (
    <Page title={t('analytics.title')} subtitle={t('analytics.subtitle')}>
      <Tiles filters={filters} />
      <Panel className="flex min-h-96 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
