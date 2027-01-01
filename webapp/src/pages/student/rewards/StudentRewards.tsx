/* Награды ученика (CTR-CIN-020, BR-055): общий экран pages/learner с данными /me/rewards и /me/reward-orders. */
import { RewardsView } from '@/pages/learner/rewards/RewardsView'
import { useMyRewardOrdersQuery, useMyRewardsQuery, useRedeemRewardMutation } from '../api/studentApi'

export function StudentRewards() {
  const [redeem, state] = useRedeemRewardMutation()
  return (
    <RewardsView
      catalog={useMyRewardsQuery()}
      orders={useMyRewardOrdersQuery()}
      redeem={{ redeem: (rid, idempotencyKey) => redeem({ rid, idempotencyKey }).unwrap(), busy: state.isLoading }}
    />
  )
}
