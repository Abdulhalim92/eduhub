/* «Истекающие подписки» (PLT-DSH-030): центры платных тарифов, которым скоро продлевать подписку. */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Tiles } from './components/Tiles'
import { Filters } from './Filters'
import { Header } from './Header'
import { Table } from './Table'
import { useExpiringFilters } from './use-expiring-filters'

export function Expiring() {
  const { t } = useTranslation()
  const filters = useExpiringFilters()
  return (
    <Page title={t('expiring.title')} subtitle={t('expiring.subtitle')} actions={<Header filters={filters} />}>
      <Tiles filters={filters} />
      <Panel className="flex min-h-96 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
