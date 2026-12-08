/* «Зарплата» (CTR-PAY): схемы расчёта преподавателей и ведомость начислений за месяц.
   Начисления создаёт сервер при проведении занятия; ручных начислений и выплат на сервере нет. */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { FilterChip, FilterSelect } from '@/components/filters'
import { Page } from '@/components/Page'
import { Panel } from '@/components/Panel'
import { StatTile } from '@/components/StatTile'
import { Button } from '@/components/ui/button'
import { useGetGroupDirectoryQuery } from '@/features/cabinet/api/directoryApi'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useNames } from '@/features/cabinet/use-names'
import { formatMoney } from '@/lib/format'
import { currentPeriod, periodLabel } from '@/lib/period'
import { useUrlFilters } from '@/lib/use-url-filters'
import { useGetAccrualsQuery, useGetSchemesQuery, useGetTeachersQuery } from './api/salaryApi'
import { AccrualsList } from './components/AccrualsList'
import { SchemeDialog, type SchemeDialogState } from './components/SchemeDialog'
import { SchemesList } from './components/SchemesList'

const TABS = ['schemes', 'accruals'] as const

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
  const f = useUrlFilters({ tab: 'schemes', period: currentPeriod(), teacher: '' }, { tab: TABS })
  const tab = f.values.tab as (typeof TABS)[number]
  const centerId = center?.id ?? 0
  const teacherId = Number(f.values.teacher) || undefined
  const teachers = useGetTeachersQuery(centerId, { skip: !center }).data ?? []
  const groups = useGetGroupDirectoryQuery(centerId, { skip: !center }).data ?? []
  const schemes = useGetSchemesQuery({ centerId, teacherId }, { skip: !center || tab !== 'schemes' })
  const accruals = useGetAccrualsQuery({ centerId, teacherId, ...monthRange(f.values.period) }, { skip: !center || tab !== 'accruals' })
  const [dialog, setDialog] = useState<SchemeDialogState | null>(null)
  const writable = center?.status === 'active'

  const teacherName = (id: number) => teachers.find(x => x.id === id)?.name ?? names.staff(id)
  const groupName = (id: number) => names.group(id)
  const total = (accruals.data ?? []).reduce((sum, a) => sum + a.amount, 0)
  const reset = f.isFiltered(['teacher']) ? () => f.reset(['teacher']) : undefined

  const header = writable && tab === 'schemes' && (
    <Button size="lg" onClick={() => setDialog({ teacherId })}>
      <Plus aria-hidden />
      {t('salary.add')}
    </Button>
  )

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
          {tab === 'accruals' && (
            <label className="flex items-center gap-2 text-xs text-slate-500">
              {t('charges.fields.period')}
              <input type="month" value={f.values.period} onChange={e => f.set('period', e.target.value)} className="rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-xs" />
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
      {center && <SchemeDialog state={dialog} centerId={centerId} teachers={teachers} groups={groups} teacher={teacherName} group={groupName} onClose={() => setDialog(null)} />}
    </Page>
  )
}
