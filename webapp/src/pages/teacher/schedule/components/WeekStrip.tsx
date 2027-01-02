/* Полоса 7 дней: день недели, число, количество уроков; выбор дня оставляет в списке только его, повторное нажатие — снимает. */
import { useTranslation } from 'react-i18next'
import { parseDay, useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import type { ScheduleItem } from '../../api/types'

type Props = { days: string[]; today: string; selected: string; items: ScheduleItem[]; onSelect: (day: string) => void }

export function WeekStrip({ days, today, selected, items, onSelect }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  return (
    <div className="grid grid-cols-7 gap-1.5" role="group" aria-label={t('teacher.schedule.days')}>
      {days.map(d => {
        const n = items.filter(s => s.date === d).length
        const date = parseDay(d)
        return (
          <button
            key={d}
            type="button"
            aria-pressed={selected === d}
            aria-label={t('teacher.schedule.dayLabel', { day: dates.weekdayDay(date), count: n })}
            onClick={() => onSelect(d)}
            className={cn(
              'flex flex-col items-center gap-0.5 rounded-xl border py-2 transition',
              selected === d ? 'border-brand bg-brand text-white' : 'border-slate-200 bg-white text-heading hover:border-brand/50',
              d === today && selected !== d && 'border-brand/60',
            )}
          >
            <span className={cn('text-[10px] uppercase', selected === d ? 'text-white/80' : 'text-slate-500')}>{dates.weekdayShort(date)}</span>
            <span className="text-sm font-bold tabular-nums">{date.getDate()}</span>
            <span className={cn('h-4 text-[10px] font-semibold', selected === d ? 'text-white' : n > 0 ? 'text-brand' : 'text-slate-300')}>{n > 0 ? n : '·'}</span>
          </button>
        )
      })}
    </div>
  )
}
