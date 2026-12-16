/* Строка использования лимита: подпись, полоса и «used из limit · pct%». Цвет полосы: до 80 % — норма, от 80 % — у лимита (BR-021), от 100 % — превышен. */
import { useTranslation } from 'react-i18next'
import type { UsageItem } from '@/features/centers/api/types'
import { cn } from '@/lib/utils'

export function UsageRow({ u }: { u: UsageItem }) {
  const { t } = useTranslation()
  return (
    <div className="flex items-center gap-3 text-[11px]">
      <span className="w-28 text-slate-600">{u.label}</span>
      <div className="h-1.5 flex-1 overflow-hidden rounded-full bg-slate-200" aria-hidden>
        <div
          className={cn('h-full', u.pct >= 100 ? 'bg-rose-500' : u.pct >= 80 ? 'bg-amber-500' : 'bg-emerald-500')}
          style={{ width: `${Math.min(100, u.pct)}%` }}
        />
      </div>
      <span className="w-28 text-right font-semibold text-slate-700 tabular-nums">{t('planChange.usage', { used: u.used, limit: u.limit, pct: u.pct })}</span>
    </div>
  )
}
