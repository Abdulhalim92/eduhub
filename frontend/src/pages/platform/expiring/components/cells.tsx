/* Ячейки «Истекающих подписок»: одно и то же содержимое в таблице и в карточке на узком экране. */
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { CenterDto } from '@/features/centers/api/types'
import { expiryLabel } from '@/features/centers/expiry-label'
import { formatDayFromNow } from '@/lib/format'
import { cn } from '@/lib/utils'

export function CenterInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  return (
    <>
      <div className="font-semibold text-heading">{c.name}</div>
      <div className="text-[11px] text-slate-400">{t('centers.row.cityOwner', { city: c.city, owner: c.owner })}</div>
    </>
  )
}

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

/** Работа с клиентом: напоминание и счёт на продление. */
export function WorkInfo({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  return (
    <div className="flex flex-wrap gap-1.5">
      <StatusBadge tone={c.reminded ? 'emerald' : 'slate'}>{c.reminded ? t('expiring.reminded') : t('expiring.notReminded')}</StatusBadge>
      {c.invoice && <StatusBadge tone="indigo">{t('expiring.invoiceBadge', { id: c.invoice })}</StatusBadge>}
    </div>
  )
}
