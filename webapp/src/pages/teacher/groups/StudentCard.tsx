/* Карточка ученика своей группы (LRN-TCH-070, BR-062): посещаемость, средняя оценка, баллы группы, пропуски без причины,
   последние 5 проведённых занятий с отметкой и «Написать родителю». Данные — только журнал этой группы; телефонов,
   долгов, платежей, баланса баллов и фото нет. Родитель открывает диалог чата (существующий или новый — решает сервер). */
import { ChevronLeft, ChevronRight, MessageSquare, Plus } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate, useParams } from 'react-router'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { ListEmpty } from '@/global/components/list-states'
import { parseDay, useDates } from '@/lib/dates'
import { useOpenDialogMutation } from '@/pages/chats/api/chatApi'
import { useTeacherStudentQuery } from '../api/teacherApi'
import type { AttendanceStatus, StudentLessonMark } from '../api/types'
import { pctText } from './components/studentStats'

const TONE: Record<AttendanceStatus, BadgeTone> = { present: 'emerald', late: 'amber', absent: 'rose', excused: 'slate' }

export function StudentCard() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const params = useParams()
  const groupId = Number(params.id)
  const studentId = Number(params.sid)
  const valid = Number.isInteger(groupId) && Number.isInteger(studentId)
  const q = useTeacherStudentQuery({ groupId, studentId }, { skip: !valid })
  const [openDialog, opening] = useOpenDialogMutation()

  const back = (
    <Link to={`/teacher/groups/${groupId}`} className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline">
      <ChevronLeft className="size-4" aria-hidden />
      {t('teacher.student.back')}
    </Link>
  )

  if (!valid || (q.error && !q.data))
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel>
          {!valid || (isApiError(q.error) && q.error.code === 'NOT_FOUND') ? (
            <p className="py-10 text-center text-sm text-slate-500">{t('teacher.student.notFound')}</p>
          ) : (
            <QueryError error={q.error} onRetry={() => q.refetch()} />
          )}
        </Panel>
      </div>
    )
  if (!q.data)
    return (
      <div className="flex flex-col gap-4" aria-busy>
        {back}
        <div className="h-40 animate-pulse rounded-2xl bg-white/70" />
        <div className="h-64 animate-pulse rounded-2xl bg-white/70" />
      </div>
    )

  const s = q.data
  const parents = s.parents ?? []
  const lessons = s.lastLessons ?? []
  const write = async (accountId: number) => {
    try {
      const d = await openDialog(accountId).unwrap()
      navigate(`/teacher/chats/${d.id}`, { state: { peer: d.peer } })
    } catch (e) {
      toast.error(errorMessage(e, t('chats.writeAdminError')))
    }
  }
  const tiles = [
    { label: t('teacher.student.attendance'), value: pctText(s.attendancePct) },
    { label: t('teacher.student.avg'), value: pctText(s.avgGradePct) },
    { label: t('teacher.student.points'), value: String(s.points) },
    { label: t('teacher.student.absences'), value: String(s.absences) },
  ]

  return (
    <div className="flex flex-col gap-4">
      {back}
      <Panel className="p-4 sm:p-5">
        <div className="flex items-start justify-between gap-3">
          <h1 className="text-lg font-extrabold text-heading">{s.name}</h1>
          {s.status !== 'active' && <StatusBadge tone="slate">{t('teacher.groups.blocked')}</StatusBadge>}
        </div>
        <dl className="mt-4 grid grid-cols-2 gap-2 sm:grid-cols-4">
          {tiles.map(x => (
            <div key={x.label} className="rounded-xl bg-slate-50 px-3 py-2.5 text-center">
              <dt className="text-[11px] text-slate-500">{x.label}</dt>
              <dd className="mt-0.5 text-lg font-extrabold text-heading tabular-nums">{x.value}</dd>
            </div>
          ))}
        </dl>
        <p className="mt-3 text-[11px] text-slate-500">{t('teacher.student.hint')}</p>
        {s.status === 'active' && (
          <Button variant="outline" className="mt-3" asChild>
            <Link to={`/teacher/groups/${groupId}?tab=points&student=${s.id}`}>
              <Plus aria-hidden />
              {t('teacher.student.grant')}
            </Link>
          </Button>
        )}
      </Panel>

      <Panel className="p-4 sm:p-5">
        <h2 className="text-sm font-bold text-heading">{t('teacher.student.parents')}</h2>
        {parents.length === 0 ? (
          <p className="mt-2 text-xs text-slate-500">{t('teacher.student.noParents')}</p>
        ) : (
          <ul className="mt-2 flex flex-col divide-y divide-slate-100">
            {parents.map(p => (
              <li key={p.accountId} className="flex items-center justify-between gap-3 py-2.5">
                <div className="min-w-0">
                  <div className="truncate text-sm font-semibold text-heading">{p.name || t('teacher.student.parent')}</div>
                  {p.relation && <div className="text-[11px] text-slate-500">{p.relation}</div>}
                </div>
                <Button variant="outline" size="sm" disabled={opening.isLoading} onClick={() => write(p.accountId)}>
                  <MessageSquare aria-hidden />
                  {opening.isLoading && opening.originalArgs === p.accountId ? t('chats.opening') : t('teacher.student.write')}
                </Button>
              </li>
            ))}
          </ul>
        )}
      </Panel>

      <Panel className="overflow-hidden">
        <h2 className="px-4 pt-4 text-sm font-bold text-heading sm:px-5">{t('teacher.student.lastLessons')}</h2>
        {lessons.length === 0 ? (
          <ListEmpty text={t('teacher.student.noLessons')} />
        ) : (
          <ul className="mt-2 divide-y divide-slate-100">
            {lessons.map(l => (
              <LessonRow key={l.lessonId} l={l} />
            ))}
          </ul>
        )}
      </Panel>
    </div>
  )
}

function LessonRow({ l }: { l: StudentLessonMark }) {
  const { t } = useTranslation()
  const dates = useDates()
  const status = l.status === 'late' && l.lateMin > 0 ? `${t('teacher.lesson.status.late')} · ${l.lateMin}′` : t(`teacher.lesson.status.${l.status}`)
  return (
    <li>
      <Link to={`/teacher/lessons/${l.lessonId}`} className="flex items-center gap-3 px-4 py-3 transition hover:bg-slate-50 sm:px-5">
        <div className="min-w-0 flex-1">
          <div className="text-sm font-semibold text-heading">
            {dates.dayMonth(parseDay(l.date))} · {l.startTime}
          </div>
          {l.tags && <div className="mt-0.5 truncate text-[11px] text-slate-500">{l.tags}</div>}
          {l.comment && <div className="mt-0.5 line-clamp-2 break-words text-[11px] text-slate-500">{l.comment}</div>}
        </div>
        {l.grade !== null && (
          <span className="text-sm font-bold text-heading tabular-nums">{l.gradeScale ? t('teacher.student.gradeOf', { grade: l.grade, scale: l.gradeScale }) : l.grade}</span>
        )}
        <StatusBadge tone={TONE[l.status]}>{status}</StatusBadge>
        <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
      </Link>
    </li>
  )
}
