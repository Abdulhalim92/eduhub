/* Значение правила скидки словами: «10 %» или «200 сомони», со сроком. */
import type { TFunction } from 'i18next'
import { formatDay, formatMoney } from '@/lib/format'
import type { DiscountRule } from './api/types'

export const ruleValue = (r: DiscountRule) => (r.kind === 'percent' ? `${r.percent ?? 0} %` : formatMoney(r.amount ?? 0))

export const ruleUntil = (t: TFunction, r: DiscountRule) => (r.validUntil ? t('discounts.until', { date: formatDay(r.validUntil) }) : t('discounts.forever'))
