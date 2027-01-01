/* Главная ученика (LRN-PRN-030): приветствие, ближайшее занятие, баллы и долг, достижения (BR-052), оценка центра и курса (BR-051). */
import { useMemo } from 'react'
import { Greeting } from '@/pages/home/Greeting'
import { addDays, isoDay, today } from '@/lib/dates'
import { NextLessonCard } from '@/pages/learner/components/NextLessonCard'
import { Summary } from '@/pages/learner/components/Summary'
import { AchievementsCard } from '@/pages/learner/achievements/AchievementsCard'
import { RatingsCard } from '@/pages/learner/ratings/RatingsCard'
import { getSession } from '@/lib/session'
import { useMyAchievementsQuery, useMyChargesQuery, useMyPointsQuery, useMyRatingsQuery, useMyScheduleQuery, useRateMutation } from '../api/studentApi'

export function StudentHome() {
  // месяц вперёд — как у сервера по умолчанию, но с явными датами: ключ запроса не меняется весь день
  const range = useMemo(() => {
    const d = today()
    return { from: isoDay(d), to: isoDay(addDays(d, 30)) }
  }, [])
  const schedule = useMyScheduleQuery(range)
  const points = useMyPointsQuery()
  const charges = useMyChargesQuery()
  const ratings = useMyRatingsQuery()
  const achievements = useMyAchievementsQuery()
  const [rate, rating] = useRateMutation()
  const session = getSession()
  const group = schedule.data?.group

  return (
    <div className="flex flex-col gap-4">
      <Greeting role="student" />
      <NextLessonCard q={schedule} scheduleTo="/student/study" />
      <Summary points={points} charges={charges} financeTo="/student/finance" />
      <AchievementsCard q={achievements} />
      {session && session.centerId > 0 && (
        <RatingsCard
          ratings={ratings}
          center={{ id: session.centerId, name: session.centerName }}
          course={group?.courseId ? { id: group.courseId, title: group.courseTitle || group.course } : null}
          action={{ rate: req => rate(req).unwrap(), busy: rating.isLoading }}
        />
      )}
    </div>
  )
}
