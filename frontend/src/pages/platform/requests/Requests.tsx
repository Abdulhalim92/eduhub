/* «Заявки на подключение» (PLT-CTR-070): очередь заявок, которые центры оставили на странице входа. SuperAdmin одобряет заявку —
   центр создаётся с администратором и временным паролем (PLT-CTR-020) — или отклоняет с причиной. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import type { ConnectRequest } from './api/types'
import { ApproveDialog } from './components/ApproveDialog'
import { DeclineDialog } from './components/DeclineDialog'
import { Filters } from './Filters'
import { Table } from './Table'
import { useRequestsFilters } from './use-requests-filters'

export function Requests() {
  const { t } = useTranslation()
  const filters = useRequestsFilters()
  const [approving, setApproving] = useState<ConnectRequest | null>(null)
  const [declining, setDeclining] = useState<ConnectRequest | null>(null)
  return (
    <Page title={t('requests.title')} subtitle={t('requests.subtitle')}>
      <Panel className="flex min-h-120 flex-col overflow-hidden">
        <Filters filters={filters} />
        <Table filters={filters} onApprove={setApproving} onDecline={setDeclining} />
      </Panel>
      <ApproveDialog request={approving} onClose={() => setApproving(null)} />
      <DeclineDialog request={declining} onClose={() => setDeclining(null)} />
    </Page>
  )
}
