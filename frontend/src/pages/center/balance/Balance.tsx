/* «Баланс и счета» (CTR-STL-010): взаиморасчёты центра с платформой — баланс, открытые счета (оплата онлайн или с баланса),
   запросы на пополнение, журнал операций — всё из GET /centers/{id}/settlement. Пополняет баланс только платформа;
   касса и платежи учеников сюда не попадают (BR-022). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetSettlementQuery } from './api/balanceApi'
import { Invoices } from './components/Invoices'
import { Ledger } from './components/Ledger'
import { Tiles } from './components/Tiles'
import { TopUpRequestDialog, TopUpRequests } from './components/TopUpRequests'

export function Balance() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const [requesting, setRequesting] = useState(false)
  const { data, error, refetch } = useGetSettlementQuery(center?.id ?? 0, { skip: !center })
  return (
    <Page
      title={t('balance.title')}
      subtitle={t('balance.subtitle')}
      actions={center && <Button onClick={() => setRequesting(true)}>{t('balance.requests.open')}</Button>}
    >
      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !data || !center ? (
        <div className="h-64 animate-pulse rounded-2xl bg-slate-100" aria-busy />
      ) : (
        <>
          <Tiles balance={data.balance} available={data.available} sms={data.smsBalance} />
          <Invoices centerId={center.id} items={data.invoices} />
          <TopUpRequests items={data.topUpRequests} />
          <Ledger items={data.ledger} />
          <TopUpRequestDialog open={requesting} centerId={center.id} onClose={() => setRequesting(false)} />
        </>
      )}
    </Page>
  )
}
