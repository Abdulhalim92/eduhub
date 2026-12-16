/* «Сотрудники» (CTR-STF-010): активные сотрудники центра. Число ограничено тарифом (BR-023): лимит, «у лимита»
   и возможность добавить приходят с сервера (meta), экран их не пересчитывает. */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { LimitCard } from './components/LimitCard'
import { Filters } from './Filters'
import { Header } from './Header'
import { Table } from './Table'
import { useStaff, useStaffFilters } from './use-staff-filters'

export function Staff() {
  const { t } = useTranslation()
  const filters = useStaffFilters()
  const data = useStaff(filters).data
  return (
    <Page title={t('staff.title')} subtitle={t('staff.subtitle')} actions={<Header filters={filters} />}>
      {data && <LimitCard data={data} />}
      <Panel className="flex min-h-96 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
