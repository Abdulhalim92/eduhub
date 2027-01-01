/* Главная родителя (LRN-PRN-010): приветствие, выбранный ребёнок, его ближайшее занятие, баллы и долг, достижения (BR-052), оценка центра и курса (BR-051). */
import { useMemo } from 'react'
import { useTranslation } from 'react-i18next'
import { addDays, isoDay, today } from '@/lib/dates'
import { NextLessonCard } from '@/pages/learner/components/NextLessonCard'
import { Summary } from '@/pages/learner/components/Summary'
import { Greeting } from '@/pages/home/Greeting'
import { AchievementsCard } from '@/pages/learner/achievements/AchievementsCard'
import { RatingsCard } from '@/pages/learner/ratings/RatingsCard'
import { useChildAchievementsQuery, useChildChargesQuery, useChildPointsQuery, useChildRateMutation, useChildRatingsQuery, useChildScheduleQuery } from '../api/parentApi'
import { ChildGate } from '../components/ChildGate'
import { useCurrentChild } from '../lib/child'

export function ParentHome() {
  return (
    <div className="flex flex-col gap-4">
      <Greeting role="parent" />
      <ChildGate>
        <ChildOverview />
      </ChildGate>
    </div>
  )
}

function ChildOverview() {
  const { t } = useTranslation()
  const child = useCurrentChild()
  const sid = child.studentId
  const range = useMemo(() => {
    const d = today()
    return { from: isoDay(d), to: isoDay(addDays(d, 30)) }
  }, [])
  const schedule = useChildScheduleQuery({ sid, ...range })
  const points = useChildPointsQuery(sid)
  const charges = useChildChargesQuery(sid)
  const ratings = useChildRatingsQuery(sid)
  const achievements = useChildAchievementsQuery(sid)
  const [rate, rating] = useChildRateMutation()
  const group = schedule.data?.group
  return (
    <>
      <NextLessonCard q={schedule} scheduleTo={`/parent/schedule?child=${sid}`} noGroupText={t('parent.noGroup')} />
      <Summary points={points} charges={charges} financeTo={`/parent/finance?child=${sid}`} />
      <AchievementsCard q={achievements} />
      <RatingsCard
        ratings={ratings}
        center={{ id: child.centerId, name: child.centerName }}
        course={group?.courseId ? { id: group.courseId, title: group.courseTitle || group.course } : null}
        action={{ rate: req => rate({ sid, ...req }).unwrap(), busy: rating.isLoading }}
      />
    </>
  )
}
