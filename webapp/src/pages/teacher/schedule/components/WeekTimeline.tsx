/* Вид «Неделя»: таймлайн Пн–Вс по часам, урок — блок по времени начала и длительности; накладки видны наложением блоков
   (такие уроки делят ширину колонки). На телефоне таблица прокручивается по горизонтали. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { parseDay, useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import type { ScheduleItem } from '../../api/types'
import { timelineBounds, toMin } from '../../lib/schedule'
import { endTime } from '../../lib/time'
import { slotAction, slotKey } from '../../today/useOpenSlot'

const PX_PER_MIN = 0.9

type Props = { days: string[]; today: string; items: ScheduleItem[]; highlight: string; busy: boolean; onOpen: (s: ScheduleItem) => void }

export function WeekTimeline({ days, today, items, highlight, busy, onOpen }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const { from, to } = timelineBounds(items)
  const height = (to - from) * PX_PER_MIN
  const hours = Array.from({ length: (to - from) / 60 + 1 }, (_, i) => from + i * 60)

  return (
    <Panel className="overflow-x-auto p-3">
      <div className="grid min-w-[640px] grid-cols-[2.5rem_repeat(7,minmax(0,1fr))] gap-x-1">
        <div />
        {days.map(d => (
          <div key={d} className={cn('pb-2 text-center text-[11px] font-semibold first-letter:uppercase', d === today ? 'text-brand' : 'text-slate-600')}>
            {dates.weekdayShort(parseDay(d))} {parseDay(d).getDate()}
          </div>
        ))}
        <div className="relative" style={{ height }}>
          {hours.map(h => (
            <span key={h} className="absolute right-1 -translate-y-1/2 text-[10px] text-slate-400 tabular-nums" style={{ top: (h - from) * PX_PER_MIN }}>
              {String(h / 60).padStart(2, '0')}:00
            </span>
          ))}
        </div>
        {days.map(d => (
          <div key={d} className={cn('relative rounded-lg', d === highlight ? 'bg-brand-subtle/60' : 'bg-slate-50')} style={{ height }}>
            {hours.map(h => (
              <div key={h} className="absolute inset-x-0 border-t border-slate-200/70" style={{ top: (h - from) * PX_PER_MIN }} />
            ))}
            {layout(items.filter(s => s.date === d)).map(({ slot, col, cols }) => {
              const action = slotAction(slot)
              return (
                <button
                  key={slotKey(slot)}
                  type="button"
                  disabled={(action === 'none' && !slot.substitute) || busy}
                  onClick={() => onOpen(slot)}
                  aria-label={t('teacher.schedule.slotLabel', { time: slot.startTime, group: slot.groupName })}
                  className={cn(
                    'absolute overflow-hidden rounded-md border px-1 py-0.5 text-left text-[10px] leading-tight transition disabled:cursor-default',
                    slot.status === 'conducted' ? 'border-emerald-200 bg-emerald-50 text-emerald-900' : 'border-brand/30 bg-white text-heading hover:border-brand',
                    slot.substitute && slot.status !== 'conducted' && 'border-amber-300 bg-amber-50',
                    cols > 1 && 'ring-1 ring-rose-300',
                  )}
                  style={{
                    top: (toMin(slot.startTime) - from) * PX_PER_MIN,
                    height: Math.max(slot.durationMin * PX_PER_MIN, 18),
                    left: `${(col / cols) * 100}%`,
                    width: `${100 / cols}%`,
                  }}
                >
                  <span className="block font-semibold tabular-nums">
                    {slot.startTime}–{endTime(slot.startTime, slot.durationMin)}
                  </span>
                  <span className="block truncate">{slot.groupName}</span>
                  {slot.substitute && <span className="block truncate font-semibold text-amber-800">{t('teacher.day.substitute')}</span>}
                </button>
              )
            })}
          </div>
        ))}
      </div>
      {items.length === 0 && <p className="pt-3 text-center text-sm text-slate-400">{t('teacher.schedule.empty')}</p>}
    </Panel>
  )
}

/** Колонки для пересекающихся уроков дня: каждому — номер колонки и число колонок в его группе пересечений. */
function layout(items: ScheduleItem[]) {
  const sorted = [...items].sort((a, b) => a.startTime.localeCompare(b.startTime))
  const out: { slot: ScheduleItem; col: number; cols: number }[] = []
  let cluster: { slot: ScheduleItem; col: number; end: number }[] = []
  let clusterEnd = -1
  const flush = () => {
    const cols = Math.max(1, ...cluster.map(c => c.col + 1))
    for (const c of cluster) out.push({ slot: c.slot, col: c.col, cols })
    cluster = []
  }
  for (const slot of sorted) {
    const start = toMin(slot.startTime)
    const end = start + slot.durationMin
    if (cluster.length > 0 && start >= clusterEnd) flush()
    const used = new Set(cluster.filter(c => c.end > start).map(c => c.col))
    let col = 0
    while (used.has(col)) col++
    cluster.push({ slot, col, end })
    clusterEnd = Math.max(clusterEnd, end)
  }
  if (cluster.length > 0) flush()
  return out
}
