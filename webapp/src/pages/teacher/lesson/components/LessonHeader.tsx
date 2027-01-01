/* Шапка занятия: группа, дата и время, статус, таймер идущего урока (прошло, план, превышение), «Начать» и «Закончить». */
import { Play, Square } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import { parseDay, useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import type { Lesson } from '../../api/types'
import { clockAt, formatClock, formatOvertime, lessonTimer, timeRange, useNow } from '../../lib/time'

type Props = {
  lesson: Lesson
  groupName: string
  starting: boolean
  finishing: boolean
  onStart: () => void
  onFinish: () => void
}

export function LessonHeader({ lesson, groupName, starting, finishing, onStart, onFinish }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const running = lesson.status !== 'conducted' && lesson.startedAt !== null
  const status = lesson.status === 'conducted' ? 'conducted' : running ? 'running' : 'planned'

  return (
    <Panel className="p-5">
      <div className="flex items-start justify-between gap-3">
        <div className="min-w-0">
          <h2 className="truncate text-base font-extrabold text-heading">{groupName}</h2>
          <p className="text-sm text-slate-600 first-letter:uppercase">
            {dates.weekdayDay(parseDay(lesson.date))} · <span className="tabular-nums">{timeRange(lesson.startTime, lesson.durationMin)}</span>
          </p>
        </div>
        <StatusBadge tone={status === 'conducted' ? 'emerald' : status === 'running' ? 'indigo' : 'slate'}>{t(`teacher.lesson.${status}`)}</StatusBadge>
      </div>

      {running && lesson.startedAt && <Timer startedAt={lesson.startedAt} durationMin={lesson.durationMin} />}

      {lesson.status === 'conducted' && (
        <p className="mt-3 text-xs text-slate-500">
          {lesson.startedAt && `${t('teacher.lesson.startedAt', { time: clockAt(lesson.startedAt) })} · `}
          {lesson.actualDurationMin !== null && t('teacher.lesson.actual', { actual: lesson.actualDurationMin, planned: lesson.durationMin })}
        </p>
      )}

      {status === 'planned' && (
        <Button className="mt-4 h-11 w-full text-sm sm:w-auto sm:px-6" disabled={starting} onClick={onStart}>
          <Play aria-hidden />
          {starting ? t('teacher.lesson.starting') : t('teacher.lesson.start')}
        </Button>
      )}
      {running && (
        <Button variant="outline" className="mt-4 h-11 w-full text-sm sm:w-auto sm:px-6" disabled={finishing} onClick={onFinish}>
          <Square aria-hidden />
          {finishing ? t('teacher.lesson.finishing') : t('teacher.lesson.finish')}
        </Button>
      )}
    </Panel>
  )
}

function Timer({ startedAt, durationMin }: { startedAt: string; durationMin: number }) {
  const { t } = useTranslation()
  const now = useNow(1000)
  const v = lessonTimer(startedAt, durationMin, now)
  return (
    <div className="mt-4 rounded-xl bg-slate-50 p-3">
      <div className="flex items-end justify-between gap-3">
        <div>
          <div className="text-[11px] font-medium text-slate-500">{t('teacher.lesson.elapsed')}</div>
          <div className="text-2xl font-extrabold text-heading tabular-nums" role="timer">
            {formatClock(v.elapsedSec)}
          </div>
        </div>
        <div className="text-right text-[11px] text-slate-500">
          <div>{t('teacher.lesson.planMin', { min: durationMin })}</div>
          {v.isOvertime && (
            <div className="font-semibold text-rose-600">
              {t('teacher.lesson.overtime')} {formatOvertime(v.overtimeSec)}
            </div>
          )}
        </div>
      </div>
      <div className="mt-2 h-1.5 overflow-hidden rounded-full bg-slate-200" aria-hidden>
        <div className={cn('h-full rounded-full', v.isOvertime ? 'bg-rose-500' : v.isEndingSoon ? 'bg-amber-500' : 'bg-brand')} style={{ width: `${v.progress * 100}%` }} />
      </div>
      {v.isEndingSoon && <p className="mt-2 text-[11px] font-medium text-amber-700">{t('teacher.lesson.endingSoon')}</p>}
    </div>
  )
}
