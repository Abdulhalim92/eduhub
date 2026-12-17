/* Ячейки заявок филиалов: статус, языки описания (заполнено ли от 20 символов). */
import { useTranslation } from 'react-i18next'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { cn } from '@/lib/utils'
import type { BranchDesc, BranchStatus } from '../api/types'

const TONE: Record<BranchStatus, BadgeTone> = { pending: 'indigo', published: 'emerald', returned: 'amber', rejected: 'rose' }

export function BranchStatusBadge({ status }: { status: BranchStatus }) {
  const { t } = useTranslation()
  return <StatusBadge tone={TONE[status]}>{t(`branches.status.${status}`)}</StatusBadge>
}

export function Languages({ desc }: { desc: BranchDesc }) {
  const { t } = useTranslation()
  return (
    <span className="flex gap-1.5">
      {(['ru', 'tj', 'en'] as const).map(k => {
        const filled = desc[k].trim().length >= 20
        return (
          <span
            key={k}
            title={filled ? t('branches.langFilled') : t('branches.langEmpty')}
            className={cn('rounded-md px-1.5 py-0.5 text-[11px] font-semibold', filled ? 'bg-emerald-100 text-emerald-800' : 'bg-slate-100 text-slate-400')}
          >
            {k.toUpperCase()}
          </span>
        )
      })}
    </span>
  )
}
