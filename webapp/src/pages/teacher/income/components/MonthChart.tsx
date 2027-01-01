/* «По месяцам»: столбцы итога за 6 месяцев, выплаченная часть — тёмная. Нажатие на столбец выбирает месяц.
   Без библиотеки графиков: высоты в процентах от максимума, цвета — токены темы. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { cn } from '@/lib/utils'
import type { SalaryMonth } from '../../api/types'
import { monthBars } from '../../lib/income'

type Props = { months: string[]; items?: SalaryMonth[]; error: unknown; onRetry: () => void; selected: string; onPeriod: (p: string) => void }

export function MonthChart({ months, items, error, onRetry, selected, onPeriod }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const short = (p: string) => dates.period(p).split(' ')[0].slice(0, 3)
  const bars = items ? monthBars(months, items) : null

  return (
    <Panel className="p-4 sm:p-5">
      <div className="flex items-baseline justify-between gap-2">
        <h2 className="text-sm font-bold text-heading">{t('teacher.income.chart')}</h2>
        <span className="flex items-center gap-3 text-[11px] text-slate-500">
          <span className="flex items-center gap-1">
            <span className="size-2.5 rounded-sm bg-brand-light" aria-hidden />
            {t('teacher.income.legendNet')}
          </span>
          <span className="flex items-center gap-1">
            <span className="size-2.5 rounded-sm bg-brand" aria-hidden />
            {t('teacher.income.legendPaid')}
          </span>
        </span>
      </div>
      {error && !bars ? (
        <QueryError error={error} onRetry={onRetry} />
      ) : !bars ? (
        <div className="mt-4 h-36 animate-pulse rounded-xl bg-slate-100" aria-busy />
      ) : (
        <ul className="mt-4 grid h-40 grid-cols-6 items-end gap-2">
          {bars.rows.map(r => {
            const active = r.period === selected
            return (
              <li key={r.period} className="h-full">
                <button
                  type="button"
                  onClick={() => onPeriod(r.period)}
                  aria-pressed={active}
                  aria-label={`${dates.period(r.period)}: ${formatMoney(r.net)}`}
                  className="group flex h-full w-full flex-col items-center justify-end gap-1"
                >
                  <span className={cn('relative w-full max-w-10 overflow-hidden rounded-t-md bg-brand-light transition', active ? 'ring-2 ring-brand ring-offset-1' : 'group-hover:opacity-80')} style={{ height: `${Math.max(3, (r.net / bars.max) * 100)}%` }}>
                    <span className="absolute inset-x-0 bottom-0 bg-brand" style={{ height: r.net > 0 ? `${Math.min(100, (r.paid / r.net) * 100)}%` : 0 }} />
                  </span>
                  <span className={cn('text-[11px]', active ? 'font-bold text-heading' : 'text-slate-500')}>{short(r.period)}</span>
                </button>
              </li>
            )
          })}
        </ul>
      )}
    </Panel>
  )
}
