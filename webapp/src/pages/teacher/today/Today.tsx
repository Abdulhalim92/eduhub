/* «Сегодня» преподавателя (LRN-TCH-010), по образцу «Мой день» мобильного приложения: герой с идущим или ближайшим уроком,
   плитки дня, «Как работать в кабинете», «Требует внимания» (неначатые уроки, приглашения), уроки сегодня и ближайшие дни.
   Данные — расписание на 7 дней от сегодня (по Душанбе), группы (число учеников), начисления за месяц и приглашения. Экран раз в 30 с пересчитывает состояния уроков по часам. */
import { useMemo } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { parseDay, useDates } from '@/lib/dates'
import { sumMoney } from '@/lib/money'
import { useMyInvitesQuery } from '@/pages/profile/api/profileApi'
import { useSalaryAccrualsQuery, useTeacherGroupsQuery, useTeacherScheduleQuery } from '../api/teacherApi'
import type { ScheduleItem } from '../api/types'
import { dushanbeToday, heroSlot, shiftDay, slotState, useNow } from '../lib/time'
import { Attention } from './components/Attention'
import { DayTiles } from './components/DayTiles'
import { GuideButton } from './components/GuideDialog'
import { HeroCard } from './components/HeroCard'
import { SlotRow } from './components/SlotRow'
import { SubstituteDialog } from './components/SubstituteDialog'
import { slotKey, useOpenSlot } from './useOpenSlot'

export function Today() {
  const { t } = useTranslation()
  const dates = useDates()
  const now = useNow(30_000)
  const today = dushanbeToday(now)
  // ключ запроса меняется только со сменой дня
  const range = useMemo(() => ({ from: today, to: shiftDay(today, 6) }), [today])
  const schedule = useTeacherScheduleQuery(range)
  const groups = useTeacherGroupsQuery()
  const period = today.slice(0, 7)
  const accruals = useSalaryAccrualsQuery(period)
  const invites = useMyInvitesQuery()
  const { open, openNow, busy, details, showDetails, closeDetails } = useOpenSlot()

  const members = useMemo(() => new Map((groups.data ?? []).map(g => [g.id, g.members])), [groups.data])

  if (schedule.error && !schedule.data)
    return (
      <Panel>
        <QueryError error={schedule.error} onRetry={() => schedule.refetch()} />
      </Panel>
    )
  if (!schedule.data)
    return (
      <div className="flex flex-col gap-4" aria-busy>
        <div className="h-48 animate-pulse rounded-2xl bg-white/70" />
        <div className="h-24 animate-pulse rounded-2xl bg-white/70" />
        <div className="h-64 animate-pulse rounded-2xl bg-white/70" />
      </div>
    )

  const items = schedule.data
  const todays = items.filter(s => s.date === today)
  const hero = heroSlot(items, now)
  const nextToday = todays.find(s => slotState(s, now, undefined) === 'planned')
  const unmarked = todays.filter(s => slotState(s, now, undefined) === 'unmarked')
  const studentsToday = [...new Set(todays.map(s => s.groupId))].reduce((sum, id) => sum + (members.get(id) ?? 0), 0)
  const accrued = accruals.data ? sumMoney((accruals.data.accruals ?? []).map(a => a.amount)) : undefined
  const later = groupByDate(items.filter(s => s.date > today))

  return (
    <div className="flex flex-col gap-5">
      <HeroCard
        slot={hero?.slot ?? null}
        running={hero?.running ?? false}
        members={hero ? members.get(hero.slot.groupId) : undefined}
        now={now}
        busy={hero !== null && busy === slotKey(hero.slot)}
        onOpen={openNow}
        onDetails={showDetails}
      />
      <DayTiles
        lessons={todays.length}
        conducted={todays.filter(s => s.status === 'conducted').length}
        students={studentsToday}
        month={dates.period(period)}
        accrued={accrued}
        accruedError={Boolean(accruals.error)}
      />
      <GuideButton />
      <Attention slots={unmarked} invites={invites.data?.length ?? 0} busy={busy} onOpen={open} />

      <section className="flex flex-col gap-2" aria-labelledby="timeline-title">
        <h2 id="timeline-title" className="text-sm font-bold text-heading">
          {t('teacher.day.timeline')}
        </h2>
        <Panel className="overflow-hidden">
          {todays.length === 0 ? (
            <p className="px-5 py-8 text-center text-sm text-slate-400">{t('teacher.day.timelineEmpty')}</p>
          ) : (
            <ul className="divide-y divide-slate-100">
              {todays.map(s => (
                <li key={slotKey(s)}>
                  <SlotRow slot={s} state={slotState(s, now, nextToday)} members={members.get(s.groupId)} busy={busy !== null} onOpen={open} />
                </li>
              ))}
            </ul>
          )}
        </Panel>
      </section>

      <section className="flex flex-col gap-2" aria-labelledby="week-title">
        <div className="flex items-center justify-between gap-2">
          <h2 id="week-title" className="text-sm font-bold text-heading">
            {t('teacher.day.week')}
          </h2>
          <Link to="/teacher/schedule" className="text-xs font-semibold text-brand hover:underline">
            {t('teacher.day.fullSchedule')}
          </Link>
        </div>
        {later.length === 0 ? (
          <Panel>
            <p className="px-5 py-8 text-center text-sm text-slate-400">{t('teacher.day.weekEmpty')}</p>
          </Panel>
        ) : (
          <Panel className="overflow-hidden">
            {later.map(([date, slots]) => (
              <div key={date} className="border-b border-slate-100 last:border-b-0">
                <h3 className="bg-slate-50 px-4 py-2 text-xs font-semibold text-slate-600 first-letter:uppercase sm:px-5">
                  {date === shiftDay(today, 1) ? t('teacher.day.tomorrow') : dates.weekdayDay(parseDay(date))}
                </h3>
                <ul className="divide-y divide-slate-100">
                  {slots.map(s => (
                    <li key={slotKey(s)}>
                      <SlotRow slot={s} state={slotState(s, now, undefined)} members={members.get(s.groupId)} busy={busy !== null} onOpen={open} />
                    </li>
                  ))}
                </ul>
              </div>
            ))}
          </Panel>
        )}
      </section>
      <SubstituteDialog slot={details} busy={busy !== null} onClose={closeDetails} onOpen={openNow} />
    </div>
  )
}

/** Слоты по датам в порядке дат (сервер уже сортирует по дате и времени). */
function groupByDate(items: ScheduleItem[]): [string, ScheduleItem[]][] {
  const map = new Map<string, ScheduleItem[]>()
  for (const s of items) map.set(s.date, [...(map.get(s.date) ?? []), s])
  return [...map.entries()]
}
