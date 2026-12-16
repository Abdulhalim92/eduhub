/* «Биллинг SMS» (PLT-SMS-010…030): каталог пакетов, начисление пакета центру, история продаж. */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Packages } from './components/Packages'
import { Filters } from './Filters'
import { Header } from './Header'
import { Table } from './Table'
import { useSmsFilters } from './use-sms-filters'

export function Sms() {
  const { t } = useTranslation()
  const filters = useSmsFilters()
  return (
    <Page title={t('smsBilling.title')} subtitle={t('smsBilling.subtitle')} actions={<Header />}>
      <Packages />
      <Panel className="flex min-h-96 flex-col overflow-hidden" aria-labelledby="sms-sales-title">
        <h2 id="sms-sales-title" className="px-4 pt-5 text-sm font-bold text-heading sm:px-6">
          {t('smsBilling.salesTitle')}
        </h2>
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
