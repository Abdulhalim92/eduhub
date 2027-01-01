/* Переключатель месяца: назад, название, вперёд (не дальше текущего месяца). */
import { ChevronLeft, ChevronRight } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { useDates } from '@/lib/dates'
import { shiftPeriod } from '../../lib/income'

export function MonthNav({ period, current, onPeriod }: { period: string; current: string; onPeriod: (p: string) => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const btn = 'grid size-9 place-items-center rounded-lg text-slate-600 transition hover:bg-slate-100 disabled:opacity-30'
  return (
    <div className="flex items-center justify-between">
      <button type="button" className={btn} onClick={() => onPeriod(shiftPeriod(period, -1))} aria-label={t('teacher.income.prevMonth')}>
        <ChevronLeft className="size-5" aria-hidden />
      </button>
      <span className="text-sm font-semibold text-heading first-letter:uppercase" aria-live="polite">
        {dates.period(period)}
      </span>
      <button type="button" className={btn} onClick={() => onPeriod(shiftPeriod(period, 1))} disabled={period >= current} aria-label={t('teacher.income.nextMonth')}>
        <ChevronRight className="size-5" aria-hidden />
      </button>
    </div>
  )
}
