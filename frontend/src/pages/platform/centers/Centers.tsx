/* «Все центры» (PLT-CTR-010): реестр учебных центров — плитки, фильтры, таблица, страницы. */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Tiles } from './components/Tiles'
import { Filters } from './Filters'
import { Header } from './Header'
import { Table } from './Table'
import { useCentersFilters } from './use-centers-filters'

export function Centers() {
  const { t } = useTranslation()
  const filters = useCentersFilters()
  return (
    <Page title={t('centers.title')} subtitle={t('centers.subtitle')} actions={<Header />}>
      <Tiles state={filters} />
      <Panel className="flex min-h-120 flex-col overflow-hidden">
        <Filters state={filters} />
        <Table state={filters} />
      </Panel>
    </Page>
  )
}
