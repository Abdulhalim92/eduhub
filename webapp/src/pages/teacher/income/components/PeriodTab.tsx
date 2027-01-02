/* Вкладка «Период»: доход за квартал, год или диапазон до 12 месяцев (по образцу income_period_* мобильного приложения).
   Итоги и статусы месяцев — с сервера (GET …/salary/months?from&to), месяцы будущего не показываются. Разбивка по схемам
   складывается из помесячных выписок начислений (usePeriodAccruals) в дирамах. Месяц в списке открывает вкладку «Месяц». */
import { ChevronLeft, ChevronRight } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { inputClass } from '@/global/components/form-styles'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { useSalaryMonthsQuery } from '../../api/teacherApi'
import { monthsBetween, PERIOD_MAX_MONTHS, periodTotals, rangeProblem, shiftPeriod, type PeriodKind } from '../../lib/income'
import { Breakdown } from './Breakdown'
import { MONTH_TONE } from './monthStatus'
import { usePeriodAccruals } from './usePeriodAccruals'

export type PeriodValue = { kind: PeriodKind; from: string; to: string }

type Props = { value: PeriodValue; current: string; onChange: (v: PeriodValue) => void; onMonth: (period: string) => void }

const KINDS: PeriodKind[] = ['quarter', 'year', 'range']

export function PeriodTab({ value, current, onChange, onMonth }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const { kind, from, to } = value
  const problem = kind === 'range' ? rangeProblem(from, to, current) : null
  const last = to > current ? current : to
  const months = problem ? [] : monthsBetween(from, last)
  const q = useSalaryMonthsQuery({ from, to: last }, { skip: months.length === 0 })
  const acc = usePeriodAccruals(months)
  const items = [...(q.currentData ?? [])].sort((a, b) => b.period.localeCompare(a.period))
  const totals = periodTotals(items)

  const step = kind === 'year' ? 12 : 3
  const shift = (d: -1 | 1) => onChange({ kind, from: shiftPeriod(from, d * step), to: shiftPeriod(to, d * step) })
  const title = kind === 'year' ? from.slice(0, 4) : t('teacher.income.period.span', { from: dates.period(from), to: dates.period(to) })

  return (
    <div className="flex flex-col gap-4">
      <Segmented
        label={t('teacher.income.period.kindLabel')}
        value={kind}
        options={KINDS.map(k => ({ value: k, label: t(`teacher.income.period.kinds.${k}`) }))}
        onChange={k => onChange({ kind: k, from: '', to: '' })}
      />
      <Panel className="p-4 sm:p-5">
        {kind === 'range' ? (
          <div className="grid grid-cols-2 gap-3">
            <label className="flex flex-col gap-1 text-xs text-slate-500">
              {t('teacher.income.period.from')}
              <input type="month" className={inputClass(problem)} value={from} max={current} onChange={e => onChange({ kind, from: e.target.value, to })} />
            </label>
            <label className="flex flex-col gap-1 text-xs text-slate-500">
              {t('teacher.income.period.to')}
              <input type="month" className={inputClass(problem)} value={to} max={current} onChange={e => onChange({ kind, from, to: e.target.value })} />
            </label>
            {problem && (
              <p role="alert" className="col-span-2 text-xs text-rose-600">
                {t(`teacher.income.period.problem.${problem}`, { max: PERIOD_MAX_MONTHS })}
              </p>
            )}
          </div>
        ) : (
          <div className="flex items-center justify-between">
            <NavButton onClick={() => shift(-1)} label={t('teacher.income.period.prev')} icon={ChevronLeft} />
            <span className="text-sm font-semibold text-heading first-letter:uppercase" aria-live="polite">
              {title}
            </span>
            <NavButton onClick={() => shift(1)} disabled={to >= current} label={t('teacher.income.period.next')} icon={ChevronRight} />
          </div>
        )}
        {!problem && (
          <dl className="mt-4 grid grid-cols-3 gap-2 text-center">
            <Total label={t('teacher.income.period.net')} value={q.currentData ? formatMoney(totals.net) : '…'} />
            <Total label={t('teacher.income.period.paid')} value={q.currentData ? formatMoney(totals.paid) : '…'} />
            <Total label={t('teacher.income.period.rest')} value={q.currentData ? formatMoney(totals.rest) : '…'} />
          </dl>
        )}
      </Panel>

      {!problem && (
        <Panel className="overflow-hidden">
          <h2 className="px-4 pt-4 text-sm font-bold text-heading sm:px-5">{t('teacher.income.period.months')}</h2>
          {q.error && !q.currentData ? (
            <QueryError error={q.error} onRetry={() => q.refetch()} />
          ) : !q.currentData ? (
            <ListSkeleton />
          ) : items.length === 0 ? (
            <ListEmpty text={t('teacher.income.period.empty')} />
          ) : (
            <ul className="mt-2 divide-y divide-slate-100">
              {items.map(m => (
                <li key={m.period}>
                  <button type="button" onClick={() => onMonth(m.period)} className="flex w-full items-center gap-3 px-4 py-3 text-left transition hover:bg-slate-50 sm:px-5">
                    <div className="min-w-0 flex-1">
                      <div className="text-sm font-semibold text-heading first-letter:uppercase">{dates.period(m.period)}</div>
                      {m.paid > 0 && <div className="text-[11px] text-slate-500">{t('teacher.income.paidOf', { paid: formatMoney(m.paid), net: formatMoney(m.net) })}</div>}
                    </div>
                    <StatusBadge tone={MONTH_TONE[m.status]}>{t(`teacher.income.status.${m.status}`)}</StatusBadge>
                    <span className="w-28 text-right text-sm font-semibold text-heading tabular-nums">{formatMoney(m.net)}</span>
                  </button>
                </li>
              ))}
            </ul>
          )}
        </Panel>
      )}

      {!problem &&
        (acc.error ? (
          <Panel>
            <QueryError error={acc.error} onRetry={acc.retry} />
          </Panel>
        ) : acc.loading || !q.currentData ? (
          <div className="h-32 animate-pulse rounded-2xl bg-white/70" aria-busy />
        ) : (
          <Breakdown accruals={acc.accruals ?? []} entries={acc.entries ?? []} net={totals.net} />
        ))}
    </div>
  )
}

function Total({ label, value }: { label: string; value: string }) {
  return (
    <div className="rounded-xl bg-slate-50 px-2 py-2.5">
      <dt className="text-[11px] text-slate-500">{label}</dt>
      <dd className="mt-0.5 text-sm font-bold text-heading tabular-nums">{value}</dd>
    </div>
  )
}

function NavButton({ onClick, disabled, label, icon: Icon }: { onClick: () => void; disabled?: boolean; label: string; icon: typeof ChevronLeft }) {
  return (
    <button type="button" onClick={onClick} disabled={disabled} aria-label={label} className="grid size-9 place-items-center rounded-lg text-slate-600 transition hover:bg-slate-100 disabled:opacity-30">
      <Icon className="size-5" aria-hidden />
    </button>
  )
}
