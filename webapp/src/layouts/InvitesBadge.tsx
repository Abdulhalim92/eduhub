/* Число входящих приглашений в штат центра (SYS-ACC-040) на аватаре: приглашения принимаются в профиле.
   Ошибка запроса (вход без аккаунта) — счётчика нет. */
import { useTranslation } from 'react-i18next'
import { cn } from '@/lib/utils'
import { useMyInvitesQuery } from '@/pages/profile/api/profileApi'

export function InvitesBadge({ className }: { className?: string }) {
  const { t } = useTranslation()
  const q = useMyInvitesQuery(undefined, { pollingInterval: 300_000, skipPollingIfUnfocused: true })
  const n = q.data?.length ?? 0
  if (n <= 0) return null
  return (
    <span className={cn('rounded-full bg-rose-500 px-1.5 text-[10px] leading-4 font-bold text-white ring-2 ring-white', className)}>
      <span aria-hidden>{n > 9 ? '9+' : n}</span>
      <span className="sr-only">{t('layout.invitesCount', { count: n })}</span>
    </span>
  )
}
