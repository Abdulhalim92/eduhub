/* История смен тарифа центра (из журнала аудита): дата, «было → стало», причина; запланированное понижение помечено.
   Свёрнута по умолчанию — не мешает выбору нового тарифа. */
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'
import { formatDateTime } from '@/lib/format'
import type { PlanHistoryItem } from './api/types'

export function PlanHistory({ items }: { items: PlanHistoryItem[] | undefined }) {
  const { t } = useTranslation()
  if (!items?.length) return null
  return (
    <details className="group rounded-xl border border-slate-200 text-[11px]">
      <summary className="cursor-pointer list-none px-3 py-2.5 font-semibold text-slate-600 select-none">
        <span className="mr-1.5 inline-block transition group-open:rotate-90" aria-hidden>
          ›
        </span>
        {t('planChange.history.title', { count: items.length })}
      </summary>
      <ol className="flex flex-col divide-y divide-slate-100 border-t border-slate-200">
        {items.map((h, i) => (
          <li key={`${h.at}-${i}`} className="flex flex-col gap-0.5 px-3 py-2">
            <div className="flex flex-wrap items-center gap-2">
              <span className="font-semibold text-slate-700">{t('planChange.history.change', { from: h.from || '—', to: h.to || '—' })}</span>
              {h.scheduled && <StatusBadge tone="amber">{t('planChange.history.scheduled')}</StatusBadge>}
            </div>
            <span className="text-slate-400 tabular-nums">{formatDateTime(h.at)}</span>
            {h.reason && <span className="text-slate-600">{h.reason}</span>}
          </li>
        ))}
      </ol>
    </details>
  )
}
