/* Занятия группы по месяцам: дата, время, статус; сохранённое занятие открывает журнал. Месяц — по Душанбе;
   внутри месяца страницы по 10, смена месяца возвращает на первую страницу. */
import { ChevronLeft, ChevronRight } from 'lucide-react'
import { useMemo, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { parseDay, useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useGroupLessonsQuery } from '../../api/teacherApi'
import type { GroupSlot } from '../../api/types'
import { dushanbeToday, monthRange, useNow } from '../../lib/time'

type State = 'done' | 'missed' | 'planned'
const TONE: Record<State, BadgeTone> = { done: 'emerald', missed: 'amber', planned: 'slate' }
const stateOf = (s: GroupSlot, today: string): State => (s.status === 'conducted' ? 'done' : s.date < today ? 'missed' : 'planned')

export function LessonsTab({ groupId }: { groupId: number }) {
  const { t } = useTranslation()
  const dates = useDates()
  const today = dushanbeToday(useNow(60_000))
  const [offset, setOffset] = useState(0)
  const [page, setPage] = useState(1)
  const shiftMonth = (d: -1 | 1) => {
    setOffset(o => o + d)
    setPage(1)
  }
  const range = useMemo(() => monthRange(today.slice(0, 7), offset), [today, offset])
  const q = useGroupLessonsQuery({ id: groupId, from: range.from, to: range.to })
  const slots = q.currentData?.slots ?? []

  return (
    <Panel className="overflow-hidden">
      <div className="flex items-center justify-between gap-2 border-b border-slate-100 px-4 py-3 sm:px-5">
        <button type="button" onClick={() => shiftMonth(-1)} aria-label={t('teacher.groups.prevMonth')} className="rounded-lg p-1.5 text-slate-500 hover:bg-slate-100">
          <ChevronLeft className="size-4" aria-hidden />
        </button>
        <span className="text-sm font-semibold text-heading capitalize">{dates.period(range.period)}</span>
        <button type="button" onClick={() => shiftMonth(1)} aria-label={t('teacher.groups.nextMonth')} className="rounded-lg p-1.5 text-slate-500 hover:bg-slate-100">
          <ChevronRight className="size-4" aria-hidden />
        </button>
      </div>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.currentData ? (
        <ListSkeleton />
      ) : slots.length === 0 ? (
        <ListEmpty text={t('teacher.groups.noLessons')} />
      ) : (
        <>
        <ul className="divide-y divide-slate-100">
          {slots.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(s => {
            const st = stateOf(s, today)
            const body = (
              <>
                <div className="min-w-0 flex-1">
                  <div className="text-sm font-semibold text-heading first-letter:uppercase">{dates.weekdayDay(parseDay(s.date))}</div>
                  <div className="text-[11px] text-slate-500">
                    {s.startTime}
                    {s.adHoc && ` · ${t('teacher.day.extra')}`}
                    {s.movedFrom && ` · ${t('teacher.day.moved', { date: dates.dayMonth(parseDay(s.movedFrom)) })}`}
                  </div>
                </div>
                <StatusBadge tone={TONE[st]}>{t(`teacher.groups.slot.${st}`)}</StatusBadge>
                {s.lessonId && <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />}
              </>
            )
            const cls = 'flex items-center gap-3 px-4 py-3 sm:px-5'
            return (
              <li key={`${s.date}-${s.startTime}`}>
                {s.lessonId ? (
                  <Link to={`/teacher/lessons/${s.lessonId}`} className={`${cls} transition hover:bg-slate-50`}>
                    {body}
                  </Link>
                ) : (
                  <div className={cls}>{body}</div>
                )}
              </li>
            )
          })}
        </ul>
        <Pager page={page} total={slots.length} onPage={setPage} />
        </>
      )}
    </Panel>
  )
}
