/* Ближайшее занятие: день, время, курс и преподаватель; ссылка на всё расписание. */
import { CalendarDays, ChevronRight } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { addDays, isoDay, parseDay, today, useDates } from '@/lib/dates'
import type { ScheduleResponse } from '../types'
import { nextLesson, timeRange } from '../lib/lessons'

type Q = { data?: ScheduleResponse; error?: unknown; refetch: () => unknown }

/** scheduleTo — ссылка «Всё расписание» своей роли. */
export function NextLessonCard({ q, scheduleTo, noGroupText }: { q: Q; scheduleTo: string; noGroupText?: string }) {
  const { t } = useTranslation()
  const dates = useDates()

  const body = () => {
    if (q.error && !q.data) return <QueryError error={q.error} onRetry={() => q.refetch()} />
    if (!q.data) return <div className="h-16 animate-pulse rounded-xl bg-slate-100" aria-busy />
    const { group, lessons } = q.data
    if (!group) return <p className="text-sm text-slate-500">{noGroupText ?? t('student.home.noGroup')}</p>
    const lesson = nextLesson(lessons.slots ?? [], group.durationMin)
    if (!lesson) return <p className="text-sm text-slate-500">{t('student.home.noLessons')}</p>
    const day = parseDay(lesson.date)
    const dayLabel =
      lesson.date === isoDay(today()) ? t('student.home.today') : lesson.date === isoDay(addDays(today(), 1)) ? t('student.home.tomorrow') : dates.weekdayDay(day)
    return (
      <div className="flex items-start gap-3">
        <span className="flex size-12 shrink-0 items-center justify-center rounded-xl bg-brand-subtle text-brand" aria-hidden>
          <CalendarDays className="size-6" />
        </span>
        <div className="min-w-0">
          <div className="text-base font-extrabold text-heading first-letter:uppercase">{dayLabel}</div>
          <div className="text-sm font-semibold text-heading tabular-nums">{timeRange(lesson.startTime, group.durationMin)}</div>
          <div className="mt-1 truncate text-xs text-slate-500">
            {group.course || group.name}
            {group.branch && ` · ${group.branch}`}
          </div>
          {group.teacher && <div className="truncate text-xs text-slate-500">{t('student.home.teacher', { name: group.teacher })}</div>}
        </div>
      </div>
    )
  }

  return (
    <Panel className="p-5">
      <div className="mb-3 flex items-center justify-between gap-3">
        <h2 className="text-sm font-bold text-heading">{t('student.home.nextLesson')}</h2>
        <Link to={scheduleTo} className="flex items-center gap-0.5 text-xs font-semibold text-brand hover:underline">
          {t('student.home.schedule')}
          <ChevronRight className="size-3.5" aria-hidden />
        </Link>
      </div>
      {body()}
    </Panel>
  )
}
