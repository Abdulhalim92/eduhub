/* Вкладка «Месяц»: итог к выплате и статус (с сервера), «Схема выплат» (просмотр), прогноз «Этот месяц» для текущего месяца,
   график за 6 месяцев, из чего складывается итог, «По группам», начисления за занятия (по 10 на странице, фильтр по группе)
   и оценки учеников. */
import { FileText } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { formatMoney } from '@/lib/format'
import { useSalaryAccrualsQuery, useSalaryMonthsQuery } from '../../api/teacherApi'
import { lastMonths } from '../../lib/income'
import { AccrualsList } from './AccrualsList'
import { Breakdown } from './Breakdown'
import { ForecastCard } from './ForecastCard'
import { GroupShares } from './GroupShares'
import { MonthChart } from './MonthChart'
import { MonthNav } from './MonthNav'
import { MONTH_TONE } from './monthStatus'
import { RatingsCard } from './RatingsCard'
import { SchemesDialog } from './SchemesDialog'

export function MonthTab({ period, current, onPeriod }: { period: string; current: string; onPeriod: (p: string) => void }) {
  const { t } = useTranslation()
  const months = lastMonths(period, 6)
  const accruals = useSalaryAccrualsQuery(period)
  const history = useSalaryMonthsQuery({ from: months[0], to: period })
  const data = accruals.currentData
  const month = history.currentData?.find(m => m.period === period)
  const items = data?.accruals ?? []
  const [group, setGroup] = useState(0)
  const [schemesOpen, setSchemesOpen] = useState(false)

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
        <button
          type="button"
          onClick={() => setSchemesOpen(true)}
          className="mt-3 flex items-center gap-1.5 text-xs font-semibold text-brand hover:underline"
        >
          <FileText className="size-3.5" aria-hidden />
          {t('teacher.income.scheme.button')}
        </button>
      </Panel>
      {period === current && <ForecastCard />}
      <MonthChart months={months} items={history.currentData} error={history.error} onRetry={() => history.refetch()} selected={period} onPeriod={onPeriod} />
      {data && <Breakdown accruals={items} entries={data.entries ?? []} net={data.net} />}
      {data && <GroupShares accruals={items} selected={group} onSelect={setGroup} />}
      {data && <AccrualsList key={period} accruals={items} group={group} onGroup={setGroup} />}
      <RatingsCard />
      {schemesOpen && <SchemesDialog onClose={() => setSchemesOpen(false)} />}
    </div>
  )
}
