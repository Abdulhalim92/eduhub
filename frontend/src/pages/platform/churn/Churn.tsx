/* «Риск оттока» (PLT-DSH-020): центры, не заходившие больше 10 дней, по убыванию риска. */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Tiles } from './components/Tiles'
import { Filters } from './Filters'
import { Table } from './Table'
import { useChurnFilters } from './use-churn-filters'

export function Churn() {
  const { t } = useTranslation()
  const filters = useChurnFilters()
  return (
    <Page title={t('churn.title')} subtitle={t('churn.subtitle')}>
      <Tiles filters={filters} />
      <Panel className="flex min-h-96 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
