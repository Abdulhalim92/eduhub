/* Подпись и цвет статуса месяца зарплаты. */
import type { BadgeTone } from '@/global/components/StatusBadge'
import type { SalaryMonthStatus } from '../../api/types'

export const MONTH_TONE: Record<SalaryMonthStatus, BadgeTone> = { accrued: 'slate', to_pay: 'amber', partial: 'indigo', paid: 'emerald' }
