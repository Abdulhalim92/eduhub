/* Главная ученика (LRN-PRN-030): приветствие, ближайшее занятие, баллы и долг, оценка занятий месяца (LRN-PRN-040). */
import { useMemo } from 'react'
import { Greeting } from '@/pages/home/Home'
import { addDays, isoDay, today } from '@/lib/dates'
import { useMyScheduleQuery } from '../api/studentApi'
import { NextLessonCard } from './components/NextLessonCard'
import { NpsCard } from './components/NpsCard'
import { Summary } from './components/Summary'

export function StudentHome() {
  // месяц вперёд — как у сервера по умолчанию, но с явными датами: ключ запроса не меняется весь день
  const range = useMemo(() => {
    const d = today()
    return { from: isoDay(d), to: isoDay(addDays(d, 30)) }
  }, [])
  const schedule = useMyScheduleQuery(range)

  return (
    <div className="flex flex-col gap-4">
      <Greeting role="student" />
      <NextLessonCard q={schedule} />
      <Summary />
      <NpsCard />
    </div>
  )
}
