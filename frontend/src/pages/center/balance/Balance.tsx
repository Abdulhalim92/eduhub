/* «Баланс и счета» (CTR-STL-010): взаиморасчёты центра с платформой — баланс и овердрафт, открытые счета (оплата онлайн),
   журнал операций. Пополняет баланс только платформа; касса и платежи учеников сюда не попадают (BR-022). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/components/Page'
import { Panel } from '@/components/Panel'
import { QueryError } from '@/components/QueryError'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetFinanceQuery } from '@/features/finance/api/financeApi'
import { Invoices } from './components/Invoices'
import { Ledger } from './components/Ledger'
import { Tiles } from './components/Tiles'

export function Balance() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const { data, error, refetch } = useGetFinanceQuery(center?.id ?? 0, { skip: !center })
  return (
    <Page title={t('balance.title')} subtitle={t('balance.subtitle')}>
      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !data ? (
        <div className="h-64 animate-pulse rounded-2xl bg-slate-100" aria-busy />
      ) : (
        <>
          <Tiles c={data.center} />
          <Invoices centerId={data.center.id} items={data.invoices} canPay={data.center.status === 'active'} />
          <Ledger items={data.ledger} />
        </>
      )}
    </Page>
  )
}
