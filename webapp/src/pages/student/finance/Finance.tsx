/* «Оплата и баллы» ученика: общий экран pages/learner с данными /me/… и оплатой своими баллами. */
import { FinanceView } from '@/pages/learner/finance/FinanceView'
import { useMyChargesQuery, useMyFinanceQuery, useMyPointsQuery, usePayWithPointsMutation } from '../api/studentApi'

export function Finance() {
  const [pay, paying] = usePayWithPointsMutation()
  return (
    <FinanceView
      points={useMyPointsQuery()}
      charges={useMyChargesQuery()}
      finance={useMyFinanceQuery()}
      pay={{ pay: req => pay(req).unwrap(), busy: paying.isLoading }}
      rewardsTo="/student/rewards"
    />
  )
}
