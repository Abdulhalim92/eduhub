/* Итоги проведённого урока (по образцу lesson_finish_screen.dart мобильного приложения): время начала и окончания,
   посещаемость, что увидят ученик и родитель (тема, оценки, замечания, история урока), домашние задания урока с кнопкой
   «Задать ДЗ» и переход к следующему уроку сегодня. Всё — по данным сервера: сообщений родителям сервер не рассылает,
   они видят итоги в своём расписании (BR-059, LRN-TCH-060). */
import { BookOpenCheck, ChevronRight, ClipboardList, Plus } from 'lucide-react'
import { useMemo, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { useGroupHomeworksAllQuery, useLessonStoryQuery, useTeacherScheduleQuery } from '../../api/teacherApi'
import type { AttendanceRow, Lesson } from '../../api/types'
import { HomeworkForm } from '../../homework/components/HomeworkForm'
import { attendanceCounts, parseTags } from '../../lib/journal'
import { clockAt, timeRange } from '../../lib/time'

export function LessonSummary({ lesson, students }: { lesson: Lesson; students: AttendanceRow[] }) {
  const { t } = useTranslation()
  const [hwOpen, setHwOpen] = useState(false)
  const story = useLessonStoryQuery(lesson.id)
  const homeworks = useGroupHomeworksAllQuery(lesson.groupId)
  const day = useMemo(() => ({ from: lesson.date, to: lesson.date }), [lesson.date])
  const schedule = useTeacherScheduleQuery(day)

  const counts = attendanceCounts(students)
  const grades = students.filter(s => s.grade !== null).length
  const remarks = students.filter(s => parseTags(s.tags).length > 0).length
  const lessonHw = (homeworks.data ?? []).filter(h => h.lessonId === lesson.id)
  const next = (schedule.data ?? []).find(s => s.startTime > lesson.startTime && s.status !== 'conducted' && s.lessonId !== lesson.id)

  return (
    <Panel className="flex flex-col gap-4 border-emerald-200 p-5" aria-labelledby="summary-title">
      <div className="flex flex-wrap items-baseline justify-between gap-2">
        <h2 id="summary-title" className="text-sm font-bold text-heading">
          {t('teacher.summary.title')}
        </h2>
        {lesson.startedAt && lesson.conductedAt && (
          <span className="text-xs text-slate-500">{t('teacher.summary.time', { from: clockAt(lesson.startedAt), to: clockAt(lesson.conductedAt) })}</span>
        )}
      </div>

      <dl className="grid grid-cols-2 gap-2 sm:grid-cols-4">
        {(['present', 'late', 'absent', 'excused'] as const).map(k => (
          <div key={k} className="rounded-xl bg-slate-50 px-3 py-2">
            <dt className="text-[11px] text-slate-500">{t(`teacher.summary.${k}`)}</dt>
            <dd className="text-lg font-bold text-heading">{counts[k]}</dd>
          </div>
        ))}
      </dl>

      <div>
        <h3 className="text-xs font-semibold text-slate-600">{t('teacher.summary.visible')}</h3>
        <ul className="mt-2 flex flex-col gap-1.5 text-sm text-heading">
          <li className="flex gap-2">
            <BookOpenCheck className="mt-0.5 size-4 shrink-0 text-slate-400" aria-hidden />
            <span className="min-w-0">{lesson.topic.trim() ? t('teacher.summary.topic', { topic: lesson.topic }) : <span className="text-amber-700">{t('teacher.summary.noTopic')}</span>}</span>
          </li>
          <li className="flex gap-2">
            <ClipboardList className="mt-0.5 size-4 shrink-0 text-slate-400" aria-hidden />
            <span>
              {t('teacher.summary.marks', { grades, remarks })}
              {story.data !== undefined && ` · ${story.data ? t('teacher.summary.story') : t('teacher.summary.noStory')}`}
            </span>
          </li>
        </ul>
      </div>

      <div>
        <div className="flex items-center justify-between gap-2">
          <h3 className="text-xs font-semibold text-slate-600">{t('teacher.summary.homework')}</h3>
          <Button size="sm" variant="outline" onClick={() => setHwOpen(true)}>
            <Plus className="size-4" aria-hidden />
            {t('teacher.summary.addHomework')}
          </Button>
        </div>
        {homeworks.data && lessonHw.length === 0 && <p className="mt-2 text-xs text-slate-500">{t('teacher.summary.noHomework')}</p>}
        {lessonHw.length > 0 && (
          <ul className="mt-2 flex flex-col gap-1">
            {lessonHw.map(h => (
              <li key={h.id}>
                <Link to={`/teacher/groups/${lesson.groupId}/homeworks/${h.id}`} className="text-sm font-semibold text-brand hover:underline">
                  {h.title}
                </Link>
              </li>
            ))}
          </ul>
        )}
      </div>

      {next && (
        <Link
          to={next.lessonId ? `/teacher/lessons/${next.lessonId}` : '/teacher'}
          className="flex items-center justify-between gap-3 rounded-xl border border-slate-200 px-4 py-3 transition hover:border-brand/50"
        >
          <span className="min-w-0">
            <span className="block text-[11px] text-slate-500">{t('teacher.summary.next')}</span>
            <span className="block truncate text-sm font-semibold text-heading">
              {timeRange(next.startTime, next.durationMin)} · {next.groupName}
            </span>
          </span>
          <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
        </Link>
      )}

      {hwOpen && <HomeworkForm groupId={lesson.groupId} lessonId={lesson.id} onClose={() => setHwOpen(false)} />}
    </Panel>
  )
}
