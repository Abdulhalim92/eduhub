/* Расписание недели преподавателя (по образцу schedule_calendar_screen.dart мобильного приложения): неделя стрелками,
   сводка нагрузки, полоса 7 дней, вид «Список» (дни с «окнами», переходами между филиалами и накладками) или «Неделя»
   (таймлайн), фильтр по статусу. Неделя, день, вид и статус — в адресе. Данные — GET /me/teacher/schedule по активному
   центру и группы преподавателя (филиал, число учеников). Открытие урока — как на «Сегодня» (useOpenSlot). */
import { useMemo } from 'react'
import { useTranslation } from 'react-i18next'
import { FilterChip } from '@/global/components/filters'
import { ListSkeleton } from '@/global/components/list-states'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useTeacherGroupsQuery, useTeacherScheduleQuery } from '../api/teacherApi'
import { isWeekStart, summarize, weekDays, weekStart } from '../lib/schedule'
import { dushanbeToday, shiftDay, useNow } from '../lib/time'
import { SubstituteDialog } from '../today/components/SubstituteDialog'
import { useOpenSlot } from '../today/useOpenSlot'
import { Agenda } from './components/Agenda'
import { WeekHeader } from './components/WeekHeader'
import { WeekStrip } from './components/WeekStrip'
import { WeekTimeline } from './components/WeekTimeline'

const VIEWS = ['list', 'week'] as const
const STATUSES = ['all', 'planned', 'conducted'] as const
const isDay = (v: string) => /^\d{4}-\d{2}-\d{2}$/.test(v)

export function Schedule() {
  const { t } = useTranslation()
  const now = useNow(30_000)
  const today = dushanbeToday(now)
  const f = useUrlFilters({ week: weekStart(today), day: '', view: 'list', status: 'all' }, { week: isWeekStart, day: isDay, view: VIEWS, status: STATUSES })
  const monday = f.values.week
  const days = weekDays(monday)
  const range = useMemo(() => ({ from: monday, to: shiftDay(monday, 6) }), [monday])
  const schedule = useTeacherScheduleQuery(range)
  const groups = useTeacherGroupsQuery()
  const { open, openNow, busy, details, closeDetails } = useOpenSlot()

  const byGroup = useMemo(() => new Map((groups.data ?? []).map(g => [g.id, g])), [groups.data])
  const all = schedule.data ?? []
  // филиал — из слота (у групп замены его нет в списке своих групп)
  const branchOf = (id: number) => all.find(s => s.groupId === id)?.branch || byGroup.get(id)?.branch || ''
  const status = f.values.status
  const shown = all.filter(s => (status === 'all' ? true : status === 'conducted' ? s.status === 'conducted' : s.status !== 'conducted'))
  const day = days.includes(f.values.day) ? f.values.day : ''
  const summary = summarize(shown, branchOf)

  const setWeek = (w: string) => f.setMany({ week: w, day: '' })

  return (
    <div className="flex flex-col gap-4">
      <WeekHeader monday={monday} current={weekStart(today)} summary={schedule.data ? summary : null} onWeek={setWeek} />

      <WeekStrip days={days} today={today} selected={day} items={shown} onSelect={d => f.set('day', d === day ? '' : d)} />

      <div className="flex flex-wrap items-center justify-between gap-2">
        <div className="w-full sm:w-64">
          <Segmented
            label={t('teacher.schedule.view')}
            value={f.values.view as (typeof VIEWS)[number]}
            options={VIEWS.map(v => ({ value: v, label: t(`teacher.schedule.views.${v}`) }))}
            onChange={v => f.set('view', v)}
          />
        </div>
        <div className="flex flex-wrap items-center gap-2" role="group" aria-label={t('teacher.schedule.status')}>
          {STATUSES.map(s => (
            <FilterChip key={s} active={status === s} onClick={() => f.set('status', s)}>
              {t(`teacher.schedule.statuses.${s}`)}
            </FilterChip>
          ))}
          {f.isFiltered(['status', 'day']) && (
            <button type="button" onClick={() => f.reset(['status', 'day'])} className="px-2 text-xs font-semibold text-brand hover:underline">
              {t('common.resetFilters')}
            </button>
          )}
        </div>
      </div>

      {schedule.error && !schedule.data ? (
        <Panel>
          <QueryError error={schedule.error} onRetry={() => schedule.refetch()} />
        </Panel>
      ) : !schedule.data ? (
        <Panel>
          <ListSkeleton cards />
        </Panel>
      ) : f.values.view === 'week' ? (
        <WeekTimeline days={days} today={today} items={shown} highlight={day} busy={busy !== null} onOpen={open} />
      ) : (
        <Agenda
          days={day ? [day] : days}
          emptyText={t(day ? 'teacher.schedule.emptyDay' : 'teacher.schedule.empty')}
          today={today}
          now={now}
          items={shown}
          branchOf={branchOf}
          members={id => byGroup.get(id)?.members}
          busy={busy !== null}
          onOpen={open}
        />
      )}
      <SubstituteDialog slot={details} busy={busy !== null} onClose={closeDetails} onOpen={openNow} />
    </div>
  )
}
