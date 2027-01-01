/* Финансы ребёнка (LRN-PRN-030, CTR-FIN-060, CTR-FIN-065): общий экран pages/learner с данными /me/children/{sid}/… и оплатой
   баллами ребёнка. Родитель по неоплаченному месяцу может оплатить картой (только если у центра подключён эквайринг,
   onlinePay) и сообщить о переводе; заявки о переводе — отдельная вкладка. У ученика этих действий нет (BR-036). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { FinanceView } from '@/pages/learner/finance/FinanceView'
import type { Charge } from '@/pages/learner/types'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useChildChargesQuery, useChildFinanceQuery, useChildPayPointsMutation, useChildPointsQuery } from '../api/parentApi'
import { ChildGate } from '../components/ChildGate'
import { useCurrentChild } from '../lib/child'
import { PayOnlineDialog } from './PayOnlineDialog'
import { TransferDialog } from './TransferDialog'
import { Transfers } from './Transfers'

export function ParentFinance() {
  return (
    <ChildGate>
      <ChildFinance />
    </ChildGate>
  )
}

type Action = { kind: 'card' | 'transfer'; charge: Charge }

function ChildFinance() {
  const { t } = useTranslation()
  const child = useCurrentChild()
  const sid = child.studentId
  const [pay, paying] = useChildPayPointsMutation()
  const [action, setAction] = useState<Action | null>(null)
  const filters = useUrlFilters({ tab: 'charges' })

  return (
    <>
      <FinanceView
        points={useChildPointsQuery(sid)}
        charges={useChildChargesQuery(sid)}
        finance={useChildFinanceQuery(sid)}
        pay={{ pay: req => pay({ sid, ...req }).unwrap(), busy: paying.isLoading }}
        payHint={child.onlinePay ? t('parent.pay.hintCard') : t('parent.pay.hintTransfer')}
        rewardsTo={`/parent/rewards?child=${sid}`}
        debtHint={child.onlinePay ? t('parent.pay.debtCard') : t('parent.pay.debtTransfer')}
        chargeActions={c => (
          <>
            {child.onlinePay && (
              <Button size="lg" className="w-full sm:w-auto" onClick={() => setAction({ kind: 'card', charge: c })}>
                {t('parent.pay.card')}
              </Button>
            )}
            <Button variant="outline" size="lg" className="w-full sm:w-auto" onClick={() => setAction({ kind: 'transfer', charge: c })}>
              {t('parent.transfer.open')}
            </Button>
          </>
        )}
        extra={{ label: t('parent.transfer.tab'), render: (page, onPage) => <Transfers sid={sid} page={page} onPage={onPage} /> }}
      />
      {action?.kind === 'card' && <PayOnlineDialog sid={sid} charge={action.charge} onClose={() => setAction(null)} />}
      {action?.kind === 'transfer' && (
        <TransferDialog
          sid={sid}
          charge={action.charge}
          onClose={() => setAction(null)}
          onSent={() => {
            setAction(null)
            filters.set('tab', 'transfers')
          }}
        />
      )}
    </>
  )
}
