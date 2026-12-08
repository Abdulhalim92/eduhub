/* Условия схемы одной строкой: «200 сомони за занятие», «30 сомони за ученика», «20 % от 150 сомони × учеников». */
import type { TFunction } from 'i18next'
import { formatMoney } from '@/lib/format'
import type { SalaryScheme } from '../api/types'

export const schemeTerms = (t: TFunction, s: Pick<SalaryScheme, 'type' | 'rate' | 'percent' | 'lessonPrice'>) =>
  s.type === 'revshare' ? t('salary.terms.revshare', { percent: s.percent, price: formatMoney(s.lessonPrice) }) : t(`salary.terms.${s.type}`, { rate: formatMoney(s.rate) })
