/* Вкладка «Месяц»: итог к выплате и статус (с сервера), график за 6 месяцев, из чего складывается итог, начисления за занятия
   (по 10 на странице) и оценки учеников. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { formatMoney } from '@/lib/format'
import { useSalaryAccrualsQuery, useSalaryMonthsQuery } from '../../api/teacherApi'
import { lastMonths } from '../../lib/income'
import { AccrualsList } from './AccrualsList'
import { Breakdown } from './Breakdown'
import { MonthChart } from './MonthChart'
import { MonthNav } from './MonthNav'
import { MONTH_TONE } from './monthStatus'
import { RatingsCard } from './RatingsCard'

export function MonthTab({ period, current, onPeriod }: { period: string; current: string; onPeriod: (p: string) => void }) {
  const { t } = useTranslation()
  const months = lastMonths(period, 6)
  const accruals = useSalaryAccrualsQuery(period)
  const history = useSalaryMonthsQuery({ from: months[0], to: period })
  const data = accruals.currentData
  const month = history.currentData?.find(m => m.period === period)
  const items = data?.accruals ?? []

  return (
    <div className="flex flex-col gap-4">
      <Panel className="p-4 sm:p-5">
        <MonthNav period={period} current={current} onPeriod={onPeriod} />
        {accruals.error && !data ? (
          <QueryError error={accruals.error} onRetry={() => accruals.refetch()} />
        ) : !data ? (
          <div className="mt-4 h-20 animate-pulse rounded-xl bg-slate-100" aria-busy />
        ) : (
          <div className="mt-4 flex flex-col gap-1">
            <div className="flex items-center justify-between gap-2">
              <span className="text-xs text-slate-500">{t('teacher.income.net')}</span>
              {month && <StatusBadge tone={MONTH_TONE[month.status]}>{t(`teacher.income.status.${month.status}`)}</StatusBadge>}
            </div>
            <div className="text-3xl font-extrabold text-heading tabular-nums">{formatMoney(data.net)}</div>
            <p className="text-[11px] text-slate-500">
              {month && month.paid > 0
                ? t('teacher.income.paidOf', { paid: formatMoney(month.paid), net: formatMoney(month.net) })
                : period === current
                  ? t('teacher.income.running')
                  : t('teacher.income.lessons', { count: items.length })}
            </p>
          </div>
        )}
      </Panel>
      <MonthChart months={months} items={history.currentData} error={history.error} onRetry={() => history.refetch()} selected={period} onPeriod={onPeriod} />
      {data && <Breakdown accruals={items} entries={data.entries ?? []} net={data.net} />}
      {data && <AccrualsList key={period} accruals={items} />}
      <RatingsCard />
    </div>
  )
}
