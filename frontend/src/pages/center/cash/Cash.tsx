/* «Касса» (CTR-FIN-020, 040, 060, 070, 090): смена, приём оплаты, платежи со сверкой и возвратом.
   Касса и платежи учеников — только в кабинете центра, платформа их не видит (BR-022). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { ShiftCard } from './components/ShiftCard'
import { Header } from './Header'
import { Table } from './Table'

export function Cash() {
  const { t } = useTranslation()
  return (
    <Page title={t('cash.title')} subtitle={t('cash.subtitle')} actions={<Header />}>
      <ShiftCard />
      <Panel className="flex min-h-80 flex-col overflow-hidden">
        <Table />
      </Panel>
    </Page>
  )
}
