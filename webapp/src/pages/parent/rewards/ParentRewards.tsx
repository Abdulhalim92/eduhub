/* Награды ребёнка (CTR-CIN-020, BR-055, сценарий 22): родитель обменивает баллы ребёнка; данные /me/children/{sid}/…. */
import { RewardsView } from '@/pages/learner/rewards/RewardsView'
import { useChildRedeemRewardMutation, useChildRewardOrdersQuery, useChildRewardsQuery } from '../api/parentApi'
import { ChildGate } from '../components/ChildGate'
import { useCurrentChild } from '../lib/child'

export function ParentRewards() {
  return (
    <ChildGate>
      <ChildRewards />
    </ChildGate>
  )
}

function ChildRewards() {
  const sid = useCurrentChild().studentId
  const [redeem, state] = useChildRedeemRewardMutation()
  return (
    <RewardsView
      catalog={useChildRewardsQuery(sid)}
      orders={useChildRewardOrdersQuery(sid)}
      redeem={{ redeem: (rid, idempotencyKey) => redeem({ sid, rid, idempotencyKey }).unwrap(), busy: state.isLoading }}
    />
  )
}
