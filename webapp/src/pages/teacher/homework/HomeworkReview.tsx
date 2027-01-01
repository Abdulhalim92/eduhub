/* Проверка ДЗ (LRN-TCH-050, BR-047): задание и сдачи всего состава группы. Фильтр «Все / Ждут проверки / Проверено / Не сдали»
   (в адресе ?show=), сначала давно сданные работы, по 10 на странице. Строка открывает окно оценки. */
import { ChevronLeft, ChevronRight, Paperclip } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { FilterChip } from '@/global/components/filters'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useGroupHomeworksAllQuery, useHomeworkSubmissionsQuery, useTeacherLessonQuery } from '../api/teacherApi'
import type { HomeworkSubmission } from '../api/types'
import { countBy, FILTERS, gradeScaleOf, matches, sortQueue, SUB_TONE } from '../lib/homework'
import { ReviewDialog } from './components/ReviewDialog'
import { resultText } from './components/result'

export function HomeworkReview() {
  const { t } = useTranslation()
  const dates = useDates()
  const params = useParams()
  const groupId = Number(params.gid)
  const hid = Number(params.hid)
  const list = useGroupHomeworksAllQuery(groupId, { skip: !Number.isFinite(groupId) })
  const hw = list.data?.find(h => h.id === hid)
  const subs = useHomeworkSubmissionsQuery(hid, { skip: !hw })
  const lesson = useTeacherLessonQuery(hw?.lessonId ?? 0, { skip: !hw?.lessonId })
  const scale = gradeScaleOf(lesson.data?.gradeScale)
  const filters = useUrlFilters({ show: 'all' }, { show: FILTERS })
  const show = filters.values.show as (typeof FILTERS)[number]
  const [open, setOpen] = useState<HomeworkSubmission | null>(null)

  const back = (
    <Link to={`/teacher/groups/${groupId}?tab=homework`} className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline">
      <ChevronLeft className="size-4" aria-hidden />
      {t('teacher.homework.back')}
    </Link>
  )
  if (list.error && !list.data)
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel>
          <QueryError error={list.error} onRetry={() => list.refetch()} />
        </Panel>
      </div>
    )
  if (!list.data)
    return (
      <div className="flex flex-col gap-4" aria-busy>
        {back}
        <div className="h-32 animate-pulse rounded-2xl bg-white/70" />
      </div>
    )
  if (!hw)
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel>
          <p className="py-10 text-center text-sm text-slate-500">{t('teacher.homework.notFound')}</p>
        </Panel>
      </div>
    )

  const all = subs.data ?? []
  const counts = countBy(all)
  const view = paginate(sortQueue(all.filter(s => matches(s, show))), filters.page, PAGE_SIZE)

  return (
    <div className="flex flex-col gap-4">
      {back}
      <Panel className="p-4 sm:p-5">
        <div className="flex items-start justify-between gap-3">
          <h1 className="text-lg font-extrabold text-heading">{hw.title}</h1>
          <StatusBadge tone={hw.mode === 'online' ? 'indigo' : 'slate'}>{t(`teacher.homework.mode.${hw.mode}`)}</StatusBadge>
        </div>
        {hw.body && <p className="mt-1 text-sm whitespace-pre-line text-slate-700">{hw.body}</p>}
        <p className="mt-2 text-[11px] text-slate-500">
          {t('teacher.homework.given', { date: dates.date(hw.createdAt) })}
          {hw.deadline && ` · ${t('teacher.homework.deadline', { date: dates.dateTime(hw.deadline) })}`}
          {hw.mode === 'online' && ` · ${hw.acceptLate ? t('teacher.homework.lateOk') : t('teacher.homework.noLate')}`}
        </p>
      </Panel>

      <Panel className="flex min-h-64 flex-col overflow-hidden">
        <div role="group" aria-label={t('teacher.homework.filter')} className="flex flex-wrap gap-2 border-b border-slate-100 px-4 py-3 sm:px-5">
          {FILTERS.map(f => (
            <FilterChip key={f} active={show === f} onClick={() => filters.set('show', f)}>
              {t(`teacher.homework.filters.${f}`, { count: counts[f] })}
            </FilterChip>
          ))}
        </div>
        {subs.error && !subs.data ? (
          <QueryError error={subs.error} onRetry={() => subs.refetch()} />
        ) : !subs.data ? (
          <ListSkeleton />
        ) : view.total === 0 ? (
          <ListEmpty text={t('teacher.homework.queueEmpty')} onReset={show !== 'all' ? () => filters.set('show', 'all') : undefined} />
        ) : (
          <ul className="flex-1 divide-y divide-slate-100">
            {view.items.map(s => (
              <li key={s.studentId}>
                <button type="button" onClick={() => setOpen(s)} className="flex w-full items-center gap-3 px-4 py-3 text-left transition hover:bg-slate-50 sm:px-5">
                  <div className="min-w-0 flex-1">
                    <div className="truncate text-sm font-semibold text-heading">{s.studentName}</div>
                    <div className="mt-0.5 flex flex-wrap items-center gap-x-2 text-[11px] text-slate-500">
                      {s.submittedAt && <span>{dates.dateTime(s.submittedAt)}</span>}
                      {(s.fileIds?.length ?? 0) > 0 && (
                        <span className="inline-flex items-center gap-0.5">
                          <Paperclip className="size-3" aria-hidden />
                          {s.fileIds?.length}
                        </span>
                      )}
                      {resultText(t, s) && <span className="font-semibold text-heading">{resultText(t, s)}</span>}
                    </div>
                  </div>
                  <StatusBadge tone={SUB_TONE[s.status]}>{t(`teacher.homework.status.${s.status}`)}</StatusBadge>
                  <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                </button>
              </li>
            ))}
          </ul>
        )}
        <Pager page={view.page} total={view.total} onPage={filters.setPage} />
      </Panel>
      {open && <ReviewDialog homework={hw} submission={open} scale={scale} onClose={() => setOpen(null)} />}
    </div>
  )
}
