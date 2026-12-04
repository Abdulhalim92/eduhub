/* Скидки центра (CTR-FIN-100, BR-037): правила (процент или сумма, срок) и назначения ученикам с причиной.
   Ответы сервера — backend/internal/modules/cashier/discounts.go. Суммы — целые сомони. */

export type DiscountKind = 'percent' | 'fixed'

export interface DiscountRule {
  id: number
  name: string
  kind: DiscountKind
  percent?: number
  amount?: number
  /** ISO; нет — бессрочно. */
  validUntil?: string
  status: 'active' | 'archived'
}

export interface DiscountRuleInput {
  name: string
  kind: DiscountKind
  percent: number
  amount: number
  /** RFC 3339 или null — бессрочно. */
  validUntil: string | null
}

export interface DiscountAssignment {
  id: number
  ruleId: number
  rule: DiscountRule
  reason: string
  status: 'active' | 'revoked'
  assigned: string
}

/** Скидка всей семье: кому назначено в этот раз (у кого уже была — пропущены). */
export interface FamilyAssignResult {
  ruleId: number
  family: number[]
  assigned: number[]
  reason: string
}
