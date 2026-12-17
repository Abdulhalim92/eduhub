/* «B2B-биллинг и счета» (PLT-BIL-050): плитки, запросы центров на пополнение, вкладки статуса, фильтры и реестр счетов центрам. */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Tiles } from './components/Tiles'
import { TopUpRequests } from './components/TopUpRequests'
import { Filters } from './Filters'
import { Table } from './Table'
import { useBillingFilters } from './use-billing-filters'

export function Billing() {
  const { t } = useTranslation()
  const filters = useBillingFilters()
  return (
    <Page title={t('invoices.title')} subtitle={t('invoices.subtitle')}>
      <Tiles filters={filters} />
      <TopUpRequests />
      <Panel className="flex min-h-120 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
