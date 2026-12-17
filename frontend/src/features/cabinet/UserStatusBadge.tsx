/* Статус ученика или пользователя центра: «Активен» / «Заблокирован». */
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'

export function UserStatusBadge({ status }: { status: 'active' | 'blocked' }) {
  const { t } = useTranslation()
  return status === 'active' ? <StatusBadge tone="emerald">{t('users.status.active')}</StatusBadge> : <StatusBadge tone="rose">{t('users.status.blocked')}</StatusBadge>
}
