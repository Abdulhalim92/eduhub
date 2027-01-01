/* Счётчик непрочитанных сообщений у пункта «Чаты»: опрос раз в 30 секунд, пока вкладка видна (push-канала нет). */
import { useTranslation } from 'react-i18next'
import { cn } from '@/lib/utils'
import { useUnreadQuery } from '@/pages/chats/api/chatApi'

export function NavBadge({ className }: { className?: string }) {
  const { t } = useTranslation()
  const q = useUnreadQuery(undefined, { pollingInterval: 30_000, skipPollingIfUnfocused: true })
  const n = q.data ?? 0
  if (n <= 0) return null
  return (
    <span className={cn('rounded-full bg-rose-500 px-1.5 text-[10px] leading-4 font-bold text-white', className)}>
      <span aria-hidden>{n > 99 ? '99+' : n}</span>
      <span className="sr-only">{t('chats.unreadCount', { count: n })}</span>
    </span>
  )
}
