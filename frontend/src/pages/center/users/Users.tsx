/* «Пользователи» (CTR-USR-010): все люди центра одним списком. Учеников добавляют и блокируют здесь,
   сотрудников — в разделе «Сотрудники» (их число ограничено тарифом, BR-023). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/components/Page'
import { Panel } from '@/components/Panel'
import { Filters } from './Filters'
import { Header } from './Header'
import { Table } from './Table'
import { useUsersFilters } from './use-users-filters'

export function Users() {
  const { t } = useTranslation()
  const filters = useUsersFilters()
  return (
    <Page title={t('users.title')} subtitle={t('users.subtitle')} actions={<Header filters={filters} />}>
      <Panel className="flex min-h-96 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
