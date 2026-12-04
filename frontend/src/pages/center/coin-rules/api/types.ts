/* «Автоправила баллов» (CTR-CIN-010). Ответ сервера — backend/internal/modules/cabinet/coin_rules.go. */

export interface CoinRule {
  id: number
  name: string
  scope: string
  scopeLabel: string
  /** Средний процент, с которого начисляются баллы (1–100). */
  threshold: number
  coin: number
  active: boolean
  /** Подпись условия с сервера: «Средний % ≥ 90». */
  condition: string
}

export interface CoinRulesResponse {
  items: CoinRule[]
  total: number
  /** Область → подпись: { academy: 'Вся академия', course: 'Курс', group: 'Группа' }. */
  scopes: Record<string, string>
}

export interface CoinRuleInput {
  name: string
  scope: string
  threshold: number
  coin: number
}
