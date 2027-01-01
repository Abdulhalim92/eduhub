/* Достижения учеников группы по месяцам (BR-052): выдаёт система по журналу, тестам и ДЗ за прошлый месяц, преподаватель
   только смотрит. Месяц выбирается из тех, где есть достижения (по умолчанию — последний), список месяца — с сервера
   (?period=), по 10 на странице. */
import { Award, BookCheck, CalendarCheck, GraduationCap, ListChecks, type LucideIcon } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { FilterSelect } from '@/global/components/filters'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { paginate } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useGroupAchievementsQuery } from '../../api/teacherApi'
import { periodsOf, sortAchievements, valueLabel } from '../../lib/achievements'

const ICON: Record<string, LucideIcon> = {
  best_grade: GraduationCap,
  best_tests: ListChecks,
  best_exams: Award,
  no_absences: CalendarCheck,
  best_homework: BookCheck,
}

export function AchievementsTab({ groupId }: { groupId: number }) {
  const { t, i18n } = useTranslation()
  const dates = useDates()
  const all = useGroupAchievementsQuery({ id: groupId, period: '' })
  const periods = periodsOf(all.data ?? [])
  const [picked, setPicked] = useState('')
  const period = picked && periods.includes(picked) ? picked : (periods[0] ?? '')
  const month = useGroupAchievementsQuery({ id: groupId, period }, { skip: !period })
  const [page, setPage] = useState(1)
  const view = paginate(sortAchievements(month.currentData ?? []), page, PAGE_SIZE)

  if (all.error && !all.data)
    return (
      <Panel>
        <QueryError error={all.error} onRetry={() => all.refetch()} />
      </Panel>
    )
  if (!all.data)
    return (
      <Panel>
        <ListSkeleton />
      </Panel>
    )
  if (periods.length === 0)
    return (
      <Panel>
        <ListEmpty text={t('teacher.achievements.empty')} />
      </Panel>
    )

  return (
    <div className="flex flex-col gap-3">
      <div className="flex flex-col gap-1 sm:flex-row sm:items-center sm:justify-between">
        <FilterSelect
          label={t('teacher.achievements.month')}
          value={period}
          onChange={v => {
            setPicked(v)
            setPage(1)
          }}
        >
          {periods.map(p => (
            <option key={p} value={p}>
              {dates.period(p)}
            </option>
          ))}
        </FilterSelect>
        <p className="text-[11px] text-slate-500">{t('teacher.achievements.hint')}</p>
      </div>
      <Panel className="overflow-hidden">
        {month.error && !month.currentData ? (
          <QueryError error={month.error} onRetry={() => month.refetch()} />
        ) : !month.currentData ? (
          <ListSkeleton />
        ) : view.total === 0 ? (
          <ListEmpty text={t('teacher.achievements.emptyMonth')} />
        ) : (
          <>
            <ul className="divide-y divide-slate-100">
              {view.items.map(a => {
                const Icon = ICON[a.kind] ?? Award
                const v = valueLabel(a.kind, a.value, i18n.language)
                return (
                  <li key={`${a.period}-${a.kind}-${a.studentId}`} className="flex items-center gap-3 px-4 py-3 sm:px-5">
                    <span className="flex size-9 shrink-0 items-center justify-center rounded-full bg-amber-100 text-amber-700" aria-hidden>
                      <Icon className="size-4" />
                    </span>
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-sm font-semibold text-heading">{a.studentName}</div>
                      <div className="truncate text-[11px] text-slate-500">{t(`teacher.achievements.kind.${a.kind}`, { defaultValue: a.title })}</div>
                    </div>
                    {v && <span className="shrink-0 text-xs font-bold text-heading">{t(`teacher.achievements.value.${v.key}`, { value: v.value })}</span>}
                  </li>
                )
              })}
            </ul>
            <Pager page={view.page} total={view.total} onPage={setPage} />
          </>
        )}
      </Panel>
    </div>
  )
}
