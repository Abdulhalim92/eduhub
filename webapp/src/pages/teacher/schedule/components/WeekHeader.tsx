/* Неделя стрелками («Эта неделя» — возврат к текущей) и сводка нагрузки: уроки, часы, группы, окна, накладки. */
import { ChevronLeft, ChevronRight } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { parseDay, useDates } from '@/lib/dates'
import type { WeekSummary } from '../../lib/schedule'
import { shiftDay } from '../../lib/time'

type Props = { monday: string; current: string; summary: WeekSummary | null; onWeek: (monday: string) => void }

export function WeekHeader({ monday, current, summary, onWeek }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const btn = 'grid size-9 place-items-center rounded-lg text-slate-600 transition hover:bg-slate-100'
  const hours = summary ? Math.round((summary.minutes / 60) * 10) / 10 : 0
  return (
    <Panel className="flex flex-col gap-3 p-4">
      <div className="flex items-center justify-between gap-2">
        <button type="button" className={btn} onClick={() => onWeek(shiftDay(monday, -7))} aria-label={t('teacher.schedule.prevWeek')}>
          <ChevronLeft className="size-5" aria-hidden />
        </button>
        <div className="flex flex-col items-center text-center" aria-live="polite">
          <span className="text-sm font-semibold text-heading">
            {dates.dayMonth(parseDay(monday))} – {dates.dayMonth(parseDay(shiftDay(monday, 6)))}
          </span>
          {monday !== current && (
            <button type="button" onClick={() => onWeek(current)} className="text-[11px] font-semibold text-brand hover:underline">
              {t('teacher.schedule.thisWeek')}
            </button>
          )}
        </div>
        <button type="button" className={btn} onClick={() => onWeek(shiftDay(monday, 7))} aria-label={t('teacher.schedule.nextWeek')}>
          <ChevronRight className="size-5" aria-hidden />
        </button>
      </div>
      {summary ? (
        <dl className="grid grid-cols-3 gap-2 text-center sm:grid-cols-5">
          <Tile label={t('teacher.schedule.lessons')} value={String(summary.lessons)} sub={t('teacher.schedule.conducted', { count: summary.conducted })} />
          <Tile label={t('teacher.schedule.hours')} value={String(hours).replace('.', ',')} />
          <Tile label={t('teacher.schedule.groups')} value={String(summary.groups)} />
          <Tile label={t('teacher.schedule.windows')} value={String(summary.windows)} />
          <Tile label={t('teacher.schedule.overlaps')} value={String(summary.overlaps)} warn={summary.overlaps > 0} />
        </dl>
      ) : (
        <div className="h-14 animate-pulse rounded-xl bg-slate-100" aria-busy />
      )}
    </Panel>
  )
}

function Tile({ label, value, sub, warn }: { label: string; value: string; sub?: string; warn?: boolean }) {
  return (
    <div className={warn ? 'rounded-xl bg-rose-50 px-2 py-2' : 'rounded-xl bg-slate-50 px-2 py-2'}>
      <dt className="truncate text-[11px] text-slate-500">{label}</dt>
      <dd className={warn ? 'text-base font-bold text-rose-700' : 'text-base font-bold text-heading'}>{value}</dd>
      {sub && <dd className="truncate text-[10px] text-slate-500">{sub}</dd>}
    </div>
  )
}
