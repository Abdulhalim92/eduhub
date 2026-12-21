/* Лимиты тарифа центра (BR-021): занято из лимита по каждому ресурсу; «у лимита» — янтарный, исчерпан — красный (решает сервер). */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { ProgressBar } from '@/global/components/ProgressBar'
import type { CenterDto } from '@/features/centers/api/types'
import { cn } from '@/lib/utils'

export function LimitsCard({ c, onChangePlan }: { c: CenterDto; onChangePlan: (() => void) | null }) {
  const { t } = useTranslation()
  return (
    <Panel className="p-5 sm:p-6">
      <div className="flex items-center justify-between gap-3">
        <h2 className="text-sm font-bold text-heading">{t('centerPage.limits.title', { plan: c.plan })}</h2>
        {onChangePlan && (
          <button type="button" onClick={onChangePlan} className="text-xs font-semibold text-brand hover:underline">
            {t('centerPage.limits.change')}
          </button>
        )}
      </div>
      <ul className="mt-4 flex flex-col gap-4">
        {c.usage.map(u => (
          <li key={u.key}>
            <div className="flex items-baseline justify-between gap-3 text-xs">
              <span className="font-semibold text-slate-700">{u.label}</span>
              <span className={cn('tabular-nums', u.full ? 'text-rose-600' : u.near ? 'text-amber-600' : 'text-slate-500')}>
                <b className="font-bold text-heading">{u.used}</b> {t('centerPage.limits.of')} {u.limit}
              </span>
            </div>
            <ProgressBar pct={u.pct} className="h-2" barClassName={u.full ? 'bg-rose-500' : u.near ? 'bg-amber-500' : 'bg-brand'} />
          </li>
        ))}
      </ul>
    </Panel>
  )
}
