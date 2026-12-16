/* «Группы» (CTR-GRP-010): учебные группы центра — курс, филиал, преподаватель, расписание, места и статус. */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Filters } from './Filters'
import { Header } from './Header'
import { Table } from './Table'
import { useGroupsFilters } from './use-groups-filters'

export function Groups() {
  const { t } = useTranslation()
  const filters = useGroupsFilters()
  return (
    <Page title={t('groups.title')} subtitle={t('groups.subtitle')} actions={<Header filters={filters} />}>
      <Panel className="flex min-h-96 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
