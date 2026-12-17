/* Неделя: семь колонок на широком экране, столбик дней на телефоне. Сегодня выделено; занятие ведёт на страницу группы. */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { cn } from '@/lib/utils'
import { groupUrl } from '@/features/cabinet/group-url'
import type { ScheduleDay } from '../api/types'

/** Понедельник = 0, как в ответе сервера. */
const todayIndex = () => (new Date().getDay() + 6) % 7

export function Week({ days }: { days: ScheduleDay[] }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  const today = todayIndex()
  return (
    <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 lg:grid-cols-4 2xl:grid-cols-7">
      {days.map(d => (
        <Panel key={d.index} className={cn('overflow-hidden', d.index === today && 'border-brand')} aria-label={d.index === today ? t('schedule.today', { day: d.day }) : d.day}>
          <div className={cn('flex items-center justify-between border-b border-slate-100 px-4 py-3', d.index === today && 'bg-brand-light')}>
            <span className="text-xs font-bold text-heading">{d.day}</span>
            <span className="text-[11px] text-slate-500">{d.lessons.length ? t('schedule.lessons', { count: d.lessons.length }) : ''}</span>
          </div>
          <ul className="flex flex-col gap-2 p-2">
            {d.lessons.length === 0 ? (
              <li className="py-6 text-center text-[11px] text-slate-400">{t('schedule.noLessons')}</li>
            ) : (
              d.lessons.map(l => (
                <li key={`${l.groupId}-${l.start}`}>
                  <Link to={groupUrl(l.groupId, search)} className="block rounded-xl border border-slate-200 px-3 py-2.5 transition hover:border-brand">
                    <span className="block text-[11px] font-bold text-brand tabular-nums">
                      {l.start}–{l.end}
                    </span>
                    <span className="mt-0.5 block text-xs leading-snug font-semibold text-heading">{l.group}</span>
                    <span className="mt-1 block text-[11px] text-slate-500">{l.teacher}</span>
                    <span className="block text-[11px] text-slate-400">
                      {l.branch} · {l.members}/{l.capacity}
                    </span>
                  </Link>
                </li>
              ))
            )}
          </ul>
        </Panel>
      ))}
    </div>
  )
}
