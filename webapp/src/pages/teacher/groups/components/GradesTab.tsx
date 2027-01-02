/* Журнал оценок группы (по образцу group_gradebook_screen.dart мобильного приложения): ученики × последние 4 проведённых
   занятия за 60 дней. В ячейке — оценка с цветом по своей шкале (BR-057), «н» — не был, «у» — уважительная причина,
   «·» — был без оценки (буквы — из строк интерфейса). Последняя колонка — средняя оценка в процентах шкалы. Отдельного маршрута журнала оценок у сервера
   нет: список занятий — GET …/groups/:id/lessons, отметки — GET /me/teacher/lessons/:id по каждому из четырёх занятий.
   Строка ученика ведёт на вкладку «Баллы» с выбранным учеником. */
import { Plus } from 'lucide-react'
import { useMemo } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { parseDay, useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import { useGroupLessonsQuery, useTeacherLessonQuery } from '../../api/teacherApi'
import type { AttendanceRow, RosterStudent } from '../../api/types'
import { dushanbeToday, shiftDay, useNow } from '../../lib/time'

const COLUMNS = 4

type Cell = AttendanceRow | undefined

export function GradesTab({ groupId, students }: { groupId: number; students: RosterStudent[] }) {
  const { t } = useTranslation()
  const dates = useDates()
  const today = dushanbeToday(useNow(60_000))
  const range = useMemo(() => ({ id: groupId, from: shiftDay(today, -60), to: today }), [groupId, today])
  const lessons = useGroupLessonsQuery(range)
  const ids = (lessons.data?.slots ?? [])
    .filter(s => s.status === 'conducted' && s.lessonId !== null)
    .sort((a, b) => a.date.localeCompare(b.date) || a.startTime.localeCompare(b.startTime))
    .slice(-COLUMNS)
    .map(s => s.lessonId as number)
  // четыре запроса всегда (правило хуков); недостающие колонки пропускаются
  const q0 = useTeacherLessonQuery(ids[0] ?? 0, { skip: ids[0] === undefined })
  const q1 = useTeacherLessonQuery(ids[1] ?? 0, { skip: ids[1] === undefined })
  const q2 = useTeacherLessonQuery(ids[2] ?? 0, { skip: ids[2] === undefined })
  const q3 = useTeacherLessonQuery(ids[3] ?? 0, { skip: ids[3] === undefined })
  const details = [q0, q1, q2, q3].slice(0, ids.length)
  const failed = details.find(d => d.error && !d.data)

  if (lessons.error && !lessons.data) return <Panel><QueryError error={lessons.error} onRetry={() => lessons.refetch()} /></Panel>
  if (failed) return <Panel><QueryError error={failed.error} onRetry={() => failed.refetch()} /></Panel>
  if (!lessons.data || details.some(d => !d.data)) return <Panel><ListSkeleton /></Panel>

  const active = students.filter(s => s.status === 'active')
  if (ids.length === 0 || active.length === 0)
    return (
      <Panel>
        <ListEmpty text={t(ids.length === 0 ? 'teacher.grades.noLessons' : 'teacher.lesson.rosterEmpty')} />
      </Panel>
    )

  const cols = details.map(d => d.data!)
  const cellOf = (col: number, studentId: number): Cell => cols[col].students.find(r => r.studentId === studentId)

  return (
    <div className="flex flex-col gap-2">
      <Panel className="overflow-x-auto">
        <table className="w-full min-w-[420px] text-xs">
          <thead>
            <tr className="border-b border-slate-100 text-slate-500">
              <th scope="col" className="px-4 py-2.5 text-left font-semibold sm:px-5">
                {t('teacher.grades.student')}
              </th>
              {cols.map(c => (
                <th key={c.lesson.id} scope="col" className="px-2 py-2.5 text-center font-semibold">
                  <Link to={`/teacher/lessons/${c.lesson.id}`} className="hover:text-brand hover:underline">
                    {dates.dayMonth(parseDay(c.lesson.date))}
                  </Link>
                </th>
              ))}
              <th scope="col" className="px-2 py-2.5 text-center font-semibold">
                {t('teacher.grades.avg')}
              </th>
              <th scope="col" className="w-10 px-2">
                <span className="sr-only">{t('teacher.grades.points')}</span>
              </th>
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100">
            {active.map(s => {
              const cells = cols.map((_, i) => cellOf(i, s.id))
              const avg = average(cells)
              return (
                <tr key={s.id}>
                  <th scope="row" className="max-w-40 truncate px-4 py-2.5 text-left font-medium text-heading sm:px-5">
                    <Link to={`/teacher/groups/${groupId}/students/${s.id}`} className="hover:text-brand hover:underline">
                      {s.name}
                    </Link>
                  </th>
                  {cells.map((c, i) => (
                    <td key={i} className="px-2 py-2.5 text-center">
                      <Mark cell={c} />
                    </td>
                  ))}
                  <td className="px-2 py-2.5 text-center font-semibold text-heading tabular-nums">{avg === null ? '—' : `${avg}%`}</td>
                  <td className="px-2 py-2.5 text-center">
                    <Link
                      to={`/teacher/groups/${groupId}?tab=points&student=${s.id}`}
                      aria-label={t('teacher.grades.grant', { name: s.name })}
                      className="inline-grid size-7 place-items-center rounded-lg text-brand hover:bg-brand-subtle"
                    >
                      <Plus className="size-4" aria-hidden />
                    </Link>
                  </td>
                </tr>
              )
            })}
          </tbody>
        </table>
      </Panel>
      <p className="text-[11px] text-slate-500">{t('teacher.grades.legend')}</p>
    </div>
  )
}

/** Оценка в процентах своей шкалы. У оценки, поставленной до шкал (gradeScale null), шкала определяется по значению:
    больше 5 — стобалльная, иначе пятибалльная (других шкал у центра нет, BR-057). */
const scaleOf = (r: AttendanceRow) => r.gradeScale ?? ((r.grade ?? 0) > 5 ? 100 : 5)
const pct = (r: AttendanceRow) => Math.round(((r.grade ?? 0) / scaleOf(r)) * 100)

function average(cells: Cell[]) {
  const graded = cells.filter((c): c is AttendanceRow => c !== undefined && c.grade !== null)
  if (graded.length === 0) return null
  return Math.round(graded.reduce((s, c) => s + pct(c), 0) / graded.length)
}

function Mark({ cell }: { cell: Cell }) {
  const { t } = useTranslation()
  if (!cell) return <span className="text-slate-300">—</span>
  if (cell.status === 'absent') return <span className="font-semibold text-rose-600" title={t('teacher.grades.absent')}>{t('teacher.grades.absentShort')}</span>
  if (cell.status === 'excused') return <span className="font-semibold text-slate-500" title={t('teacher.grades.excused')}>{t('teacher.grades.excusedShort')}</span>
  if (cell.grade === null) return <span className="text-slate-400">·</span>
  const p = pct(cell)
  return (
    <span className={cn('inline-block min-w-7 rounded-md px-1.5 py-0.5 font-bold tabular-nums', p >= 80 ? 'bg-emerald-50 text-emerald-700' : p >= 60 ? 'bg-amber-50 text-amber-700' : 'bg-rose-50 text-rose-700')}>
      {cell.grade}
    </span>
  )
}
