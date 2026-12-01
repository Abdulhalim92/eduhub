/* «Журнал аудита» (PLT-AUD-010, PLT-AUD-020): критичные действия на платформе. Записи нельзя изменить или удалить (BR-010). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/components/Page'
import { Panel } from '@/components/Panel'
import { Filters } from './Filters'
import { Table } from './Table'
import { useAuditFilters } from './use-audit-filters'

export function Audit() {
  const { t } = useTranslation()
  const filters = useAuditFilters()
  return (
    <Page title={t('audit.title')} subtitle={t('audit.subtitle')}>
      <Panel className="flex min-h-96 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
