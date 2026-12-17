/* Ячейки платежей: способ оплаты, статус «Принят / Сверен / Возвращён» (сверка — по reconciledAt с сервера). */
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { Payment } from '../api/types'

export function PaymentStatus({ p }: { p: Payment }) {
  const { t } = useTranslation()
  if (p.status === 'refunded') return <StatusBadge tone="rose">{t('cash.status.refunded')}</StatusBadge>
  if (p.reconciledAt) return <StatusBadge tone="emerald">{p.selfReconciled ? t('cash.status.selfReconciled') : t('cash.status.reconciled')}</StatusBadge>
  return <StatusBadge tone="amber">{t('cash.status.accepted')}</StatusBadge>
}
