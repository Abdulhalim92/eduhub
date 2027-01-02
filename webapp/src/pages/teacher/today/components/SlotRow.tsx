/* Строка занятия: время с концом, группа, метки (замена, аудитория, перенос, доп. занятие), статус и действие. */
import { ChevronRight } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { parseDay, useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import type { ScheduleItem } from '../../api/types'
import { endTime, type SlotState } from '../../lib/time'
import { slotAction } from '../useOpenSlot'

const TONE: Record<SlotState, BadgeTone> = { done: 'emerald', running: 'indigo', unmarked: 'amber', next: 'indigo', planned: 'slate' }

type Props = { slot: ScheduleItem; state: SlotState; members?: number; busy: boolean; onOpen: (s: ScheduleItem) => void }

export function SlotRow({ slot, state, members, busy, onOpen }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const action = slotAction(slot)
  const meta = [
    slot.room,
    slot.substitute && slot.mainTeacher ? t('teacher.day.substituteFor', { name: slot.mainTeacher }) : '',
    members !== undefined ? t('teacher.day.students', { count: members }) : '',
    slot.adHoc ? t('teacher.day.extra') : '',
    slot.movedFrom ? t('teacher.day.moved', { date: dates.dayMonth(parseDay(slot.movedFrom)) }) : '',
  ].filter(Boolean)

  const body = (
    <>
      <div className="w-14 shrink-0 text-left tabular-nums">
        <div className="text-sm font-bold text-heading">{slot.startTime}</div>
        <div className="text-[11px] text-slate-500">{endTime(slot.startTime, slot.durationMin)}</div>
      </div>
      <div className="min-w-0 flex-1 text-left">
        <div className="truncate text-sm font-semibold text-heading">{slot.groupName}</div>
        {(slot.substitute || meta.length > 0) && (
          <div className="truncate text-[11px] text-slate-500">
            {slot.substitute && <span className="font-semibold text-amber-700">{t('teacher.day.substitute')}</span>}
            {slot.substitute && meta.length > 0 && ' · '}
            {meta.join(' · ')}
          </div>
        )}
      </div>
      <StatusBadge tone={TONE[state]}>{t(`teacher.day.state.${state}`)}</StatusBadge>
      {(action !== 'none' || slot.substitute) && <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />}
    </>
  )
  const cls = cn('flex w-full items-center gap-3 px-4 py-3 sm:px-5', state === 'running' && 'bg-brand-subtle/60')
  // слот замены открывает «Подробнее о замене» даже без действия
  if (action === 'none' && !slot.substitute) return <div className={cls}>{body}</div>
  return (
    <button
      type="button"
      disabled={busy}
      onClick={() => onOpen(slot)}
      aria-label={`${slot.startTime} ${slot.groupName}: ${slot.substitute ? t('teacher.day.substituteMore') : action === 'start' ? t('teacher.day.start') : t('teacher.day.openJournal')}`}
      className={cn(cls, 'transition hover:bg-slate-50 disabled:opacity-60')}
    >
      {body}
    </button>
  )
}
