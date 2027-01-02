/* Журнал занятия (LRN-TCH-010, LRN-TCH-020), по образцу журнала мобильного приложения: шапка с таймером, окно отметок (BR-046),
   тема (BR-059), ученики; у проведённого урока — итоги (LessonSummary). Отметки правятся черновиком и уходят одним запросом по «Сохранить отметки»; принимает ли журнал
   отметки, решает сервер (поле editable). Ошибку CONFLICT (журнал закрылся, урок не начат) показываем текстом сервера и
   перечитываем занятие. */
import { ChevronLeft } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { ListSkeleton } from '@/global/components/list-states'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import {
  useFinishLessonMutation,
  useSaveAttendanceMutation,
  useStartLessonMutation,
  useTeacherGroupQuery,
  useTeacherLessonQuery,
} from '../api/teacherApi'
import type { AttendanceEntry, AttendanceRow, LessonDetail } from '../api/types'
import { attendanceCounts, COMMENT_MAX, changedEntries, draftFrom, invalidComment, invalidGrade, invalidLate, type Draft } from '../lib/journal'
import { FinishDialog } from './components/FinishDialog'
import { LessonHeader } from './components/LessonHeader'
import { LessonSummary } from './components/LessonSummary'
import { StudentRow } from './components/StudentRow'
import { StoryCard } from './components/StoryCard'
import { TopicCard } from './components/TopicCard'
import { WindowBanner } from './components/WindowBanner'

export function LessonJournal() {
  const { t } = useTranslation()
  const id = Number(useParams().id)
  const q = useTeacherLessonQuery(id, { skip: !Number.isInteger(id) || id <= 0 })

  const back = (
    <Link to="/teacher" className="flex w-fit items-center gap-0.5 text-xs font-semibold text-brand hover:underline">
      <ChevronLeft className="size-4" aria-hidden />
      {t('teacher.lesson.back')}
    </Link>
  )

  if (q.error && !q.data) {
    const notFound = isApiError(q.error) && q.error.code === 'NOT_FOUND'
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel>{notFound ? <p className="px-5 py-10 text-center text-sm text-slate-500">{t('teacher.lesson.notFound')}</p> : <QueryError error={q.error} onRetry={() => q.refetch()} />}</Panel>
      </div>
    )
  }
  if (!q.data)
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel>
          <ListSkeleton cards />
        </Panel>
      </div>
    )
  return (
    <div className="flex flex-col gap-4">
      {back}
      <Journal detail={q.data} refetch={() => q.refetch()} />
    </div>
  )
}

function Journal({ detail, refetch }: { detail: LessonDetail; refetch: () => void }) {
  const { t } = useTranslation()
  const { lesson, students, gradeScale } = detail
  const group = useTeacherGroupQuery(lesson.groupId)
  const [start, starting] = useStartLessonMutation()
  const [finish, finishing] = useFinishLessonMutation()
  const [saveAttendance, saving] = useSaveAttendanceMutation()
  const [finishOpen, setFinishOpen] = useState(false)

  // черновик пересобирается, когда сервер прислал новые отметки (после сохранения или перечитывания)
  const [state, setState] = useState<{ base: AttendanceRow[]; draft: Draft }>(() => ({ base: students, draft: draftFrom(students) }))
  let draft = state.draft
  if (state.base !== students) {
    draft = draftFrom(students)
    setState({ base: students, draft })
  }
  const setEntry = (e: AttendanceEntry) => setState(s => ({ ...s, draft: { ...s.draft, [e.studentId]: e } }))
  const changed = changedEntries(draft, students)
  const entries = students.map(r => draft[r.studentId]).filter(Boolean)

  const onError = (e: unknown) => {
    toast.error(errorMessage(e, t('common.saveError')))
    if (isApiError(e) && e.code === 'CONFLICT') refetch()
  }

  /** Сохранить изменённые строки. true — сохранено или нечего сохранять. */
  const save = async (): Promise<boolean> => {
    if (changed.length === 0) return true
    if (invalidLate(Object.fromEntries(changed.map(e => [e.studentId, e]))).length > 0) {
      toast.error(t('teacher.lesson.lateInvalid'))
      return false
    }
    if (invalidComment(changed).length > 0) {
      toast.error(t('teacher.lesson.commentInvalid', { max: COMMENT_MAX }))
      return false
    }
    if (invalidGrade(changed, gradeScale).length > 0) {
      toast.error(t('teacher.lesson.gradeInvalid', { scale: gradeScale }))
      return false
    }
    try {
      await saveAttendance({ id: lesson.id, entries: changed }).unwrap()
      return true
    } catch (e) {
      onError(e)
      return false
    }
  }

  const onSave = async () => {
    if (await save()) toast.success(t('teacher.lesson.saved'))
  }

  const onStart = async () => {
    try {
      await start(lesson.id).unwrap()
      toast.success(t('teacher.lesson.started'))
    } catch (e) {
      onError(e)
    }
  }

  const onFinish = async () => {
    if (!(await save())) return
    try {
      await finish(lesson.id).unwrap()
      setFinishOpen(false)
      toast.success(t('teacher.lesson.finished'))
    } catch (e) {
      onError(e)
    }
  }

  const allPresent = () =>
    setState(s => ({
      ...s,
      draft: Object.fromEntries(Object.values(s.draft).map(e => [e.studentId, { ...e, status: 'present' as const, lateMin: 0 }])),
    }))

  return (
    <>
      <LessonHeader
        lesson={lesson}
        groupName={group.data?.name ?? t('screens.lesson')}
        starting={starting.isLoading}
        finishing={finishing.isLoading || saving.isLoading}
        onStart={onStart}
        onFinish={() => setFinishOpen(true)}
      />
      {lesson.status === 'conducted' && <LessonSummary lesson={lesson} students={students} />}
      <WindowBanner lesson={lesson} />
      <TopicCard key={`${lesson.id}-${lesson.editable}`} lesson={lesson} courseId={group.data?.courseId ?? null} />
      <StoryCard lesson={lesson} />

      <section className="flex flex-col gap-2" aria-labelledby="roster-title">
        <div className="flex items-center justify-between gap-3">
          <h2 id="roster-title" className="text-sm font-bold text-heading">
            {t('teacher.lesson.roster')}
          </h2>
          {lesson.editable && students.length > 0 && (
            <Button variant="ghost" size="sm" onClick={allPresent}>
              {t('teacher.lesson.allPresent')}
            </Button>
          )}
        </div>
        <Panel className="overflow-hidden">
          {students.length === 0 ? (
            <p className="px-5 py-10 text-center text-sm text-slate-400">{t('teacher.lesson.rosterEmpty')}</p>
          ) : (
            <ul className="divide-y divide-slate-100">
              {students.map(r => (
                <StudentRow
                  key={r.studentId}
                  row={r}
                  entry={draft[r.studentId]}
                  scale={gradeScale}
                  editable={lesson.editable}
                  dirty={changed.some(c => c.studentId === r.studentId)}
                  onChange={setEntry}
                />
              ))}
            </ul>
          )}
        </Panel>
        {students.length > 0 && <p className="text-[11px] text-slate-500">{t('teacher.lesson.counts', attendanceCounts(entries))}</p>}
      </section>

      {lesson.editable && students.length > 0 && (
        <div className="sticky bottom-20 z-10 lg:bottom-4">
          <Panel className="flex items-center justify-between gap-3 p-3 shadow-md">
            <span className="text-xs text-slate-600">{changed.length > 0 ? t('teacher.lesson.unsaved', { count: changed.length }) : t('teacher.lesson.noChanges')}</span>
            <Button className="h-10 px-5" disabled={changed.length === 0 || saving.isLoading} onClick={onSave}>
              {saving.isLoading ? t('teacher.lesson.saving') : t('teacher.lesson.save')}
            </Button>
          </Panel>
        </div>
      )}

      {finishOpen && (
        <FinishDialog
          entries={entries}
          unsaved={changed.length}
          hasTopic={lesson.topic.trim() !== ''}
          busy={finishing.isLoading || saving.isLoading}
          onClose={() => setFinishOpen(false)}
          onConfirm={onFinish}
        />
      )}
    </>
  )
}
