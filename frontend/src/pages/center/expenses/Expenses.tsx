/* «Расходы и прибыль» (CTR-FIN-080): расходы за месяц, регулярные расходы и отчёт о прибыли. */
import { Plus, Repeat, RefreshCcw } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { FilterChip } from '@/global/components/filters'
import { MonthPicker } from '@/global/components/MonthPicker'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { currentPeriod, isPeriod, periodLabel } from '@/lib/period'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetExpensesQuery, useRunRecurringMutation } from './api/expensesApi'
import { ExpenseDialogs, type ExpenseDialog } from './components/ExpenseDialogs'
import { ExpensesList } from './components/ExpensesList'
import { Profit } from './components/Profit'
import { RecurringList } from './components/RecurringList'
import { filterLabelClass } from '@/global/components/form-styles'

const TABS = ['expenses', 'recurring', 'profit'] as const

export function Expenses() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const f = useUrlFilters({ tab: 'expenses', period: currentPeriod() }, { tab: TABS, period: isPeriod })
  const tab = f.values.tab as (typeof TABS)[number]
  const centerId = center?.id ?? 0
  const expenses = useGetExpensesQuery({ centerId, period: f.values.period }, { skip: !center })
  const [run, running] = useRunRecurringMutation()
  const [dialog, setDialog] = useState<ExpenseDialog | null>(null)
  const writable = center?.status === 'active'

  const runMonth = async () => {
    try {
      const r = await run({ centerId, period: f.values.period }).unwrap()
      toast.success(t('expenses.recurringRun', { count: r.created, period: periodLabel(f.values.period) }))
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  const header = writable && (
    <div className="flex flex-wrap gap-2">
      {tab === 'recurring' ? (
        <>
          <Button variant="outline" size="lg" onClick={runMonth} disabled={running.isLoading}>
            <RefreshCcw aria-hidden />
            {t('expenses.runMonth', { period: periodLabel(f.values.period) })}
          </Button>
          <Button size="lg" onClick={() => setDialog({ kind: 'recurring' })}>
            <Repeat aria-hidden />
            {t('expenses.addRecurring')}
          </Button>
        </>
      ) : (
        <Button size="lg" onClick={() => setDialog({ kind: 'add' })}>
          <Plus aria-hidden />
          {t('expenses.add')}
        </Button>
      )}
    </div>
  )

  return (
    <Page title={t('expenses.title')} subtitle={t('expenses.subtitle')} actions={header}>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap gap-2" role="group" aria-label={t('expenses.tabs.label')}>
          {TABS.map(x => (
            <FilterChip key={x} active={tab === x} onClick={() => f.set('tab', x)}>
              {t(`expenses.tabs.${x}`)}
            </FilterChip>
          ))}
        </div>
        {tab !== 'recurring' && (
          <label className={filterLabelClass}>
            {t('charges.fields.period')}
            <MonthPicker value={f.values.period} onChange={v => f.set('period', v)} className="w-full sm:w-44" aria-label={t('charges.fields.period')} />
          </label>
        )}
      </div>
      {center && tab === 'expenses' && (
        <Panel className="overflow-hidden">
          <ExpensesList items={expenses.data?.items} error={expenses.error} onRetry={expenses.refetch} writable={!!writable} onReverse={e => setDialog({ kind: 'reverse', expense: e })} />
        </Panel>
      )}
      {center && tab === 'recurring' && (
        <Panel className="overflow-hidden">
          <RecurringList centerId={centerId} writable={!!writable} />
        </Panel>
      )}
      {center && tab === 'profit' && <Profit centerId={centerId} period={f.values.period} />}
      {center && <ExpenseDialogs dialog={dialog} centerId={centerId} categories={expenses.data?.categories ?? []} onClose={() => setDialog(null)} />}
    </Page>
  )
}
