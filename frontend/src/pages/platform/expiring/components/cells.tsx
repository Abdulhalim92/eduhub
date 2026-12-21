/* Ячейки «Истекающих подписок»: одно и то же содержимое в таблице и в карточке на узком экране. */
import { Bell } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { CenterDto } from '@/features/centers/api/types'
import { expiryLabel } from '@/features/centers/expiry-label'
import { formatDayFromNow } from '@/lib/format'
import { cn } from '@/lib/utils'

/** Срок: просрочено — красным, до 7 дней — жёлтым; под ним — дата. */
export function ExpiresInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  const d = c.expiresIn ?? 0
  return (
    <>
      <div className={cn('font-semibold', d < 0 ? 'text-rose-600' : d <= 7 ? 'text-amber-600' : 'text-slate-700')}>{expiryLabel(t, d)}</div>
      <div className="text-[11px] text-slate-400">{formatDayFromNow(d)}</div>
    </>
  )
}

/** Работа с клиентом одной меткой: счёт выставлен → напомнили → не напоминали (с кнопкой «Напомнить»). */
export function WorkInfo({ c, onRemind, reminding }: { c: CenterDto; onRemind: () => void; reminding: boolean }) {
  const { t } = useTranslation()
  if (c.invoice) return <StatusBadge tone="indigo">{t('expiring.invoiceBadge', { id: c.invoice })}</StatusBadge>
  if (c.reminded) return <StatusBadge tone="emerald">{t('expiring.reminded')}</StatusBadge>
  return (
    <button
      type="button"
      onClick={e => {
        e.stopPropagation()
        onRemind()
      }}
      disabled={reminding}
      className="inline-flex items-center gap-1.5 text-xs font-semibold text-brand hover:underline disabled:opacity-50"
    >
      <Bell className="size-3.5" aria-hidden />
      {t('expiring.remind')}
    </button>
  )
}
