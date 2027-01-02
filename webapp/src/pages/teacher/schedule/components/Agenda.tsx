/* Вид «Список»: дни недели, в каждом — уроки по времени и между ними «окно», переход в другой филиал или накладка. */
import { ArrowRightLeft, Coffee, TriangleAlert } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { parseDay, useDates } from '@/lib/dates'
import type { ScheduleItem } from '../../api/types'
import { dayPlan, type Transition } from '../../lib/schedule'
import { shiftDay, slotState } from '../../lib/time'
import { SlotRow } from '../../today/components/SlotRow'
import { slotKey } from '../../today/useOpenSlot'

type Props = {
  days: string[]
  emptyText: string
  today: string
  now: number
  items: ScheduleItem[]
  branchOf: (groupId: number) => string
  members: (groupId: number) => number | undefined
  busy: boolean
  onOpen: (s: ScheduleItem) => void
}

export function Agenda({ days, emptyText, today, now, items, branchOf, members, busy, onOpen }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const withLessons = days.filter(d => items.some(s => s.date === d))
  if (withLessons.length === 0)
    return (
      <Panel>
        <p className="px-5 py-10 text-center text-sm text-slate-400">{emptyText}</p>
      </Panel>
    )
  return (
    <Panel className="overflow-hidden">
      {withLessons.map(d => (
        <div key={d} className="border-b border-slate-100 last:border-b-0">
          <h3 className="bg-slate-50 px-4 py-2 text-xs font-semibold text-slate-600 first-letter:uppercase sm:px-5">
            {d === today ? t('teacher.day.today') : d === shiftDay(today, 1) ? t('teacher.day.tomorrow') : dates.weekdayDay(parseDay(d))}
            {branchesOf(items, d, branchOf)}
          </h3>
          <ul>
            {dayPlan(
              items.filter(s => s.date === d),
              branchOf,
            ).map(({ slot, before }) => (
              <li key={slotKey(slot)} className="border-t border-slate-100 first:border-t-0">
                {before && <TransitionRow tr={before} />}
                <SlotRow slot={slot} state={slotState(slot, now, undefined)} members={members(slot.groupId)} busy={busy} onOpen={onOpen} />
              </li>
            ))}
          </ul>
        </div>
      ))}
    </Panel>
  )
}

/** Филиалы дня, если их больше одного. */
function branchesOf(items: ScheduleItem[], day: string, branchOf: (id: number) => string) {
  const set = [...new Set(items.filter(s => s.date === day).map(s => branchOf(s.groupId)).filter(Boolean))]
  return set.length > 1 ? <span className="font-normal text-slate-500"> · {set.join(', ')}</span> : null
}

function TransitionRow({ tr }: { tr: Transition }) {
  const { t } = useTranslation()
  const h = Math.floor(tr.minutes / 60)
  const dur = h > 0 ? t('teacher.schedule.durationHM', { h, m: tr.minutes % 60 }) : t('teacher.schedule.durationM', { m: tr.minutes })
  if (tr.kind === 'overlap')
    return (
      <div className="flex items-center gap-2 bg-rose-50 px-4 py-1.5 text-[11px] font-semibold text-rose-700 sm:px-5">
        <TriangleAlert className="size-3.5 shrink-0" aria-hidden />
        {t('teacher.schedule.overlap', { minutes: tr.minutes })}
      </div>
    )
  if (tr.kind === 'move')
    return (
      <div className="flex items-center gap-2 bg-amber-50 px-4 py-1.5 text-[11px] font-semibold text-amber-800 sm:px-5">
        <ArrowRightLeft className="size-3.5 shrink-0" aria-hidden />
        <span className="truncate">{t('teacher.schedule.move', { from: tr.from, to: tr.to, minutes: tr.minutes })}</span>
      </div>
    )
  return (
    <div className="flex items-center gap-2 px-4 py-1.5 text-[11px] text-slate-500 sm:px-5">
      <Coffee className="size-3.5 shrink-0" aria-hidden />
      {t('teacher.schedule.window', { duration: dur })}
    </div>
  )
}
