/* Расписание на неделю (пн–вс): карточка группы и занятия по дням со статусом и отметкой посещаемости.
   Источник данных — параметр: ученик берёт /me/schedule, родитель — /me/children/{sid}/schedule. */
import { ChevronLeft, ChevronRight } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { isShowingPrevious } from '@/api/query-state'
import { Button } from '@/components/ui/button'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { addDays, isoDay, mondayOf, parseDay, today, useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import type { GroupSummary, LessonSlot, ScheduleResponse } from '../types'
import { Stars } from '../ratings/Stars'
import { attendanceStatus, lessonStatus, timeRange } from '../lib/lessons'

export type ScheduleQuery = { data?: ScheduleResponse; currentData?: ScheduleResponse; error?: unknown; isFetching: boolean; refetch: () => unknown }

/** week — понедельник недели «YYYY-MM-DD»; пусто — текущая неделя. */
/** useSchedule — хук запроса расписания за даты (YYYY-MM-DD включительно). */
/** noGroupText — текст, когда ученик не в группе (у родителя — о ребёнке). */
/** rating — оценка проведённых занятий (BR-051): звёзды по lessonId или «Оценить занятие». */
export function ScheduleWeek({
  week,
  onWeek,
  useSchedule,
  noGroupText,
  rating,
}: {
  week: string
  onWeek: (week: string) => void
  useSchedule: (range: { from: string; to: string }) => ScheduleQuery
  noGroupText?: string
  rating?: LessonRating
}) {
  const { t } = useTranslation()
  const dates = useDates()
  const current = isoDay(mondayOf(today()))
  const monday = week ? mondayOf(parseDay(week)) : mondayOf(today())
  const sunday = addDays(monday, 6)
  const q = useSchedule({ from: isoDay(monday), to: isoDay(sunday) })
  const go = (days: number) => {
    const next = isoDay(addDays(monday, days))
    onWeek(next === current ? '' : next)
  }

  const content = () => {
    if (q.error && !q.data) return <Panel><QueryError error={q.error} onRetry={() => q.refetch()} /></Panel>
    if (!q.data) return <Panel><ListSkeleton cards /></Panel>
    const { group, lessons } = q.data
    if (!group) return <Panel><ListEmpty text={noGroupText ?? t('student.schedule.noGroup')} /></Panel>
    const byDay = groupByDay(lessons.slots ?? [])
    return (
      <>
        <GroupCard group={group} />
        <Panel className={cn('overflow-hidden', isShowingPrevious(q) && 'opacity-60')}>
          {byDay.length === 0 ? (
            <ListEmpty text={t('student.schedule.noLessons')} />
          ) : (
            <ul className="divide-y divide-slate-100">
              {byDay.map(([date, slots]) => {
                const isToday = date === isoDay(today())
                // прошедший день приглушён: статус «Запланировано» у него значит лишь, что занятие не отмечено в журнале
                const isPast = date < isoDay(today())
                return (
                  <li key={date} className={cn('flex gap-4 px-4 py-3.5 sm:px-6', isToday && 'bg-brand-subtle/60', isPast && 'opacity-60')}>
                    <div className="w-20 shrink-0">
                      <div className={cn('text-xs font-bold uppercase', isToday ? 'text-brand' : 'text-slate-500')}>{dates.weekdayShort(parseDay(date))}</div>
                      <div className="text-sm font-semibold text-heading">{dates.dayMonth(parseDay(date))}</div>
                      {isToday && <div className="text-[10px] font-semibold text-brand">{t('student.schedule.today')}</div>}
                    </div>
                    <ul className="flex min-w-0 flex-1 flex-col gap-2">
                      {slots.map(s => {
                        const st = lessonStatus(s)
                        const att = s.attendance ? attendanceStatus(s.attendance) : undefined
                        return (
                          <li key={`${s.date}-${s.startTime}-${s.lessonId ?? 'p'}`} className="flex flex-col gap-1">
                            <div className="flex flex-wrap items-center justify-between gap-2">
                              <span className="text-sm font-semibold text-heading tabular-nums">{timeRange(s.startTime, group.durationMin)}</span>
                              <span className="flex flex-wrap gap-1.5">
                                <StatusBadge tone={st.tone}>{t(st.key)}</StatusBadge>
                                {att && <StatusBadge tone={att.tone}>{t(att.key)}</StatusBadge>}
                              </span>
                            </div>
                            {s.topic && <div className="text-[11px] text-slate-500">{s.topic}</div>}
                            {s.movedFrom && <div className="text-[11px] text-amber-700">{t('student.schedule.movedFrom', { date: dates.dayMonth(parseDay(s.movedFrom)) })}</div>}
                            {rating && s.status === 'conducted' && s.lessonId !== null && <LessonStars slot={s} lessonId={s.lessonId} rating={rating} />}
                          </li>
                        )
                      })}
                    </ul>
                  </li>
                )
              })}
            </ul>
          )}
        </Panel>
      </>
    )
  }

  return (
    <div className="flex flex-col gap-4">
      <div className="flex items-center justify-between gap-2">
        <Button variant="outline" size="icon" className="size-10" onClick={() => go(-7)} aria-label={t('student.schedule.prevWeek')}>
          <ChevronLeft aria-hidden />
        </Button>
        <div className="flex min-w-0 flex-col items-center text-center">
          <span className="text-sm font-bold text-heading">
            {dates.dayMonth(monday)} – {dates.dayMonth(sunday)}
          </span>
          {isoDay(monday) !== current && (
            <button type="button" onClick={() => onWeek('')} className="text-[11px] font-semibold text-brand hover:underline">
              {t('student.schedule.thisWeek')}
            </button>
          )}
        </div>
        <Button variant="outline" size="icon" className="size-10" onClick={() => go(7)} aria-label={t('student.schedule.nextWeek')}>
          <ChevronRight aria-hidden />
        </Button>
      </div>
      {content()}
    </div>
  )
}

function groupByDay(slots: LessonSlot[]): [string, LessonSlot[]][] {
  const map = new Map<string, LessonSlot[]>()
  for (const s of [...slots].sort((a, b) => a.date.localeCompare(b.date) || a.startTime.localeCompare(b.startTime))) {
    map.set(s.date, [...(map.get(s.date) ?? []), s])
  }
  return [...map.entries()]
}

function GroupCard({ group }: { group: GroupSummary }) {
  const { t } = useTranslation()
  const rows = [
    [t('student.schedule.group'), group.name],
    [t('student.schedule.course'), group.course],
    [t('student.schedule.teacher'), group.teacher],
    [t('student.schedule.branch'), group.branch],
    [t('student.schedule.time'), group.startTime ? t('student.schedule.timeValue', { time: group.startTime, duration: group.durationMin }) : ''],
  ].filter(([, v]) => v)
  return (
    <Panel className="p-5">
      <dl className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-5">
        {rows.map(([label, value]) => (
          <div key={label} className="min-w-0">
            <dt className="text-[11px] text-slate-500">{label}</dt>
            <dd className="text-sm font-semibold break-words text-heading">{value}</dd>
          </div>
        ))}
      </dl>
    </Panel>
  )
}

/** Оценка занятий в расписании: stars — выставленная оценка по lessonId, onRate — открыть диалог оценки. */
export type LessonRating = { stars: (lessonId: number) => number | undefined; onRate: (slot: LessonSlot, lessonId: number) => void }

function LessonStars({ slot, lessonId, rating }: { slot: LessonSlot; lessonId: number; rating: LessonRating }) {
  const { t } = useTranslation()
  const stars = rating.stars(lessonId)
  if (stars !== undefined) return <Stars stars={stars} className="self-start" />
  return (
    <button type="button" onClick={() => rating.onRate(slot, lessonId)} className="self-start text-[11px] font-semibold text-brand hover:underline">
      {t('ratings.rateLesson')}
    </button>
  )
}
