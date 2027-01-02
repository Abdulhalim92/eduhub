/* «Этот месяц» (BR-064): начислено за проведённые занятия плюс оценка оставшихся по расписанию при явке 85% состава.
   Прогноз считает сервер; это оценка, а не гарантия, — в итог к выплате и ведомость не попадает. */
import { TrendingUp } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { formatMoney } from '@/lib/format'
import { useSalaryForecastQuery } from '../../api/teacherApi'

export function ForecastCard() {
  const { t } = useTranslation()
  const q = useSalaryForecastQuery()
  const f = q.currentData
  if (q.error && !f)
    return (
      <Panel>
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      </Panel>
    )
  if (!f) return <div className="h-32 animate-pulse rounded-2xl bg-white/70" aria-busy />
  return (
    <Panel className="p-4 sm:p-5">
      <div className="flex items-center gap-2">
        <TrendingUp className="size-4 text-brand" aria-hidden />
        <h2 className="text-sm font-bold text-heading">{t('teacher.income.forecast.title')}</h2>
      </div>
      <div className="mt-3 text-xs text-slate-500">{t('teacher.income.forecast.total')}</div>
      <div className="text-2xl font-extrabold text-heading tabular-nums">≈ {formatMoney(f.total)}</div>
      <ul className="mt-2 flex flex-col gap-1 text-xs text-slate-600">
        <li>{t('teacher.income.forecast.accrued', { amount: formatMoney(f.accrued), count: f.conductedLessons })}</li>
        <li>{t('teacher.income.forecast.planned', { amount: formatMoney(f.planned), count: f.plannedLessons })}</li>
        <li className="text-slate-500">{t('teacher.income.forecast.attendance', { pct: f.attendancePct })}</li>
        {f.unpricedLessons > 0 && <li className="text-amber-700">{t('teacher.income.forecast.unpriced', { count: f.unpricedLessons })}</li>}
      </ul>
      <p className="mt-3 rounded-lg bg-amber-50 px-3 py-2 text-[11px] font-medium text-amber-800">{t('teacher.income.forecast.note')}</p>
    </Panel>
  )
}
