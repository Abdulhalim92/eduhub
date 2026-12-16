/* «Зарплата» (CTR-PAY): схемы расчёта преподавателей, начисления за месяц и ведомость к выплате
   с ручными записями (аванс, штраф, премия) и отметкой выплаты. Начисления создаёт сервер при проведении занятия. */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { FilterChip, FilterSelect } from '@/global/components/filters'
import { MonthPicker } from '@/global/components/MonthPicker'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { StatTile } from '@/global/components/StatTile'
import { Button } from '@/components/ui/button'
import { useGetGroupDirectoryQuery } from '@/features/cabinet/api/directoryApi'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useNames } from '@/features/cabinet/use-names'
import { formatMoney } from '@/lib/format'
import { currentPeriod, isPeriod, periodLabel } from '@/lib/period'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetAccrualsQuery, useGetSchemesQuery, useGetTeachersQuery } from './api/salaryApi'
import { AccrualsList } from './components/AccrualsList'
import { EntryDialog } from './components/EntryDialog'
import { PayrollTab } from './components/PayrollTab'
import { SchemeDialog, type SchemeDialogState } from './components/SchemeDialog'
import { SchemesList } from './components/SchemesList'
import { filterLabelClass } from '@/global/components/form-styles'

const TABS = ['schemes', 'accruals', 'payroll'] as const

/** Первый и последний день месяца «YYYY-MM» для фильтра ведомости. */
const monthRange = (period: string) => {
  const [y, m] = period.split('-').map(Number)
  const last = new Date(Date.UTC(y, m, 0)).getUTCDate()
  return { from: `${period}-01`, to: `${period}-${String(last).padStart(2, '0')}` }
}

export function Salary() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const names = useNames()
  const f = useUrlFilters({ tab: 'schemes', period: currentPeriod(), teacher: '' }, { tab: TABS, period: isPeriod })
  const tab = f.values.tab as (typeof TABS)[number]
  const centerId = center?.id ?? 0
  const teacherId = Number(f.values.teacher) || undefined
  const teachers = useGetTeachersQuery(centerId, { skip: !center }).data ?? []
  const groups = useGetGroupDirectoryQuery(centerId, { skip: !center }).data ?? []
  const schemes = useGetSchemesQuery({ centerId, teacherId }, { skip: !center || tab !== 'schemes' })
  const accruals = useGetAccrualsQuery({ centerId, teacherId, ...monthRange(f.values.period) }, { skip: !center || tab !== 'accruals' })
  const [dialog, setDialog] = useState<SchemeDialogState | null>(null)
  const [entryOpen, setEntryOpen] = useState(false)
  const monthly = tab !== 'schemes'
  const writable = center?.status === 'active'

  const teacherName = (id: number) => teachers.find(x => x.id === id)?.name ?? names.staff(id)
  const groupName = (id: number) => names.group(id)
  const total = (accruals.data ?? []).reduce((sum, a) => sum + a.amount, 0)
  const reset = f.isFiltered(['teacher']) ? () => f.reset(['teacher']) : undefined

  const header =
    writable && tab === 'schemes' ? (
      <Button size="lg" onClick={() => setDialog({ teacherId })}>
        <Plus aria-hidden />
        {t('salary.add')}
      </Button>
    ) : writable && tab === 'payroll' ? (
      <Button size="lg" onClick={() => setEntryOpen(true)}>
        <Plus aria-hidden />
        {t('salary.entries.add')}
      </Button>
    ) : null

  return (
    <Page title={t('salary.title')} subtitle={t('salary.subtitle')} actions={header}>
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div className="flex flex-wrap gap-2" role="group" aria-label={t('salary.tabs.label')}>
          {TABS.map(x => (
            <FilterChip key={x} active={tab === x} onClick={() => f.set('tab', x)}>
              {t(`salary.tabs.${x}`)}
            </FilterChip>
          ))}
        </div>
        <div className="flex flex-wrap items-center gap-3">
          <FilterSelect label={t('salary.fields.teacher')} value={f.values.teacher} onChange={v => f.set('teacher', v)}>
            <option value="">{t('salary.allTeachers')}</option>
            {teachers.map(x => (
              <option key={x.id} value={x.id}>
                {x.name}
              </option>
            ))}
          </FilterSelect>
          {monthly && (
            <label className={filterLabelClass}>
              {t('charges.fields.period')}
              <MonthPicker value={f.values.period} onChange={v => f.set('period', v)} className="w-full sm:w-44" aria-label={t('charges.fields.period')} />
            </label>
          )}
        </div>
      </div>
      {center && tab === 'schemes' && (
        <Panel className="overflow-hidden">
          <SchemesList
            items={schemes.data}
            error={schemes.error}
            onRetry={schemes.refetch}
            teacher={teacherName}
            group={groupName}
            writable={!!writable}
            onEdit={s => setDialog({ scheme: s })}
            emptyReset={reset}
          />
        </Panel>
      )}
      {center && tab === 'accruals' && (
        <>
          <div className="grid gap-4 sm:grid-cols-2">
            <StatTile label={t('salary.total')} value={formatMoney(total)} sub={periodLabel(f.values.period)} />
            <StatTile label={t('salary.count')} value={String(accruals.data?.length ?? 0)} sub={t('salary.countSub')} />
          </div>
          <Panel className="overflow-hidden">
            <AccrualsList items={accruals.data} error={accruals.error} onRetry={accruals.refetch} teacher={teacherName} emptyReset={reset} />
          </Panel>
          <p className="text-[11px] text-slate-500">{t('salary.accrualsNote')}</p>
        </>
      )}
      {center && tab === 'payroll' && (
        <PayrollTab
          centerId={centerId}
          period={f.values.period}
          range={monthRange(f.values.period)}
          teacherId={teacherId}
          teacher={teacherName}
          writable={!!writable}
          emptyReset={reset}
        />
      )}
      {center && <EntryDialog open={entryOpen} centerId={centerId} teachers={teachers} teacherId={teacherId} period={f.values.period} onClose={() => setEntryOpen(false)} />}
      {center && <SchemeDialog state={dialog} centerId={centerId} teachers={teachers} groups={groups} teacher={teacherName} group={groupName} onClose={() => setDialog(null)} />}
    </Page>
  )
}
