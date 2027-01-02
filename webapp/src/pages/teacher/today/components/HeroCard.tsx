/* Герой «Мой день»: идущий урок или ближайший (сегодня или в следующие дни), время, ученики и главная кнопка. */
import { CalendarClock, Info, Play, NotebookPen } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import { parseDay, useDates } from '@/lib/dates'
import type { ScheduleItem } from '../../api/types'
import { dushanbeToday, shiftDay, slotStartMs, timeRange } from '../../lib/time'
import { slotAction } from '../useOpenSlot'

type Props = {
  slot: ScheduleItem | null
  running: boolean
  members?: number
  now: number
  busy: boolean
  onOpen: (s: ScheduleItem) => void
  /** «Подробнее о замене» для слота замены (CTR-SCH-020). */
  onDetails: (s: ScheduleItem) => void
}

export function HeroCard({ slot, running, members, now, busy, onOpen, onDetails }: Props) {
  const { t } = useTranslation()
  const dates = useDates()

  if (!slot)
    return (
      <Panel className="p-5">
        <h2 className="text-lg font-extrabold text-heading">{t('teacher.day.noLessons')}</h2>
        <p className="mt-1 text-sm text-slate-500">{t('teacher.day.noLessonsHint')}</p>
      </Panel>
    )

  const today = dushanbeToday(now)
  const mins = Math.round((slotStartMs(slot.date, slot.startTime) - now) / 60_000)
  const when =
    slot.date === today
      ? mins <= 0
        ? t('teacher.day.startsNow')
        : mins < 60
          ? t('teacher.day.inMin', { min: mins })
          : t('teacher.day.inHours', { h: Math.floor(mins / 60), min: mins % 60 })
      : slot.date === shiftDay(today, 1)
        ? t('teacher.day.tomorrow')
        : dates.weekdayDay(parseDay(slot.date))
  const action = slotAction(slot, today)
  const where = [slot.branch, slot.room].filter(Boolean).join(' · ')

  return (
    <Panel className={running ? 'border-brand/40 p-5 ring-1 ring-brand/20' : 'p-5'}>
      <div className="flex items-center justify-between gap-3">
        <span className="text-xs font-semibold tracking-wide text-brand uppercase">{running ? t('teacher.day.running') : t('teacher.day.next')}</span>
        {!running && <span className="text-xs font-medium text-slate-500 first-letter:uppercase">{when}</span>}
      </div>
      <div className="mt-3 flex items-start gap-3">
        <span className="flex size-12 shrink-0 items-center justify-center rounded-xl bg-brand-subtle text-brand" aria-hidden>
          <CalendarClock className="size-6" />
        </span>
        <div className="min-w-0 flex-1">
          <div className="flex items-center gap-2">
            <div className="truncate text-base font-extrabold text-heading">{slot.groupName}</div>
            {slot.substitute && <StatusBadge tone="amber">{t('teacher.day.substitute')}</StatusBadge>}
          </div>
          <div className="text-sm font-semibold text-heading tabular-nums">{timeRange(slot.startTime, slot.durationMin)}</div>
          {where && <div className="mt-0.5 truncate text-xs text-slate-500">{where}</div>}
          {slot.substitute && slot.mainTeacher && (
            <div className="mt-0.5 truncate text-xs font-medium text-amber-700">{t('teacher.day.substituteFor', { name: slot.mainTeacher })}</div>
          )}
          {members !== undefined && <div className="mt-0.5 text-xs text-slate-500">{t('teacher.day.students', { count: members })}</div>}
          {slot.movedFrom && <div className="mt-0.5 text-xs font-medium text-amber-700">{t('teacher.day.moved', { date: dates.dayMonth(parseDay(slot.movedFrom)) })}</div>}
        </div>
      </div>
      {action === 'none' ? (
        <p className="mt-4 text-xs text-slate-500">{t('teacher.day.startLater')}</p>
      ) : (
        <Button className="mt-4 h-11 w-full text-sm" disabled={busy} onClick={() => onOpen(slot)}>
          {action === 'start' ? <Play aria-hidden /> : <NotebookPen aria-hidden />}
          {action === 'start' ? (busy ? t('teacher.day.starting') : t('teacher.day.start')) : t('teacher.day.openJournal')}
        </Button>
      )}
      {slot.substitute && (
        <button type="button" onClick={() => onDetails(slot)} className="mt-3 flex items-center gap-1.5 text-xs font-semibold text-brand hover:underline">
          <Info className="size-3.5" aria-hidden />
          {t('teacher.day.substituteMore')}
        </button>
      )}
    </Panel>
  )
}
