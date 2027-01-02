/* Тест преподавателя: настройки выдачи (BR-048) с правкой, вопросы с верными ответами, результаты учеников (лучший процент, попытки,
   «Сдал / Не сдал», время сдачи) и «Как увидит ученик». Сервер отдаёт весь состав: у несдавших scorePct = null — они перечислены отдельно. */
import { Check, ChevronLeft, Settings2 } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { parseDay, useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { cn } from '@/lib/utils'
import { useTeacherGroupQuery, useTeacherTestQuery, useTestResultsQuery } from '../api/teacherApi'
import type { Question, SubmittedResult, TestResult } from '../api/types'
import { useSettingsSummary } from '../lib/testSettings'
import { TestPreview } from './components/TestPreview'
import { TestSettingsDialog } from './components/TestSettingsDialogs'

const tone = (pct: number): BadgeTone => (pct >= 80 ? 'emerald' : pct >= 50 ? 'amber' : 'rose')

export function TestDetail() {
  const { t } = useTranslation()
  const dates = useDates()
  const id = Number(useParams().id)
  const test = useTeacherTestQuery(id, { skip: !Number.isFinite(id) })
  const results = useTestResultsQuery(id, { skip: !Number.isFinite(id) })
  const groupId = test.data?.groupId ?? 0
  const group = useTeacherGroupQuery(groupId, { skip: !groupId })
  const [tab, setTab] = useState<'results' | 'questions' | 'preview'>('results')
  const [editing, setEditing] = useState(false)
  const summary = useSettingsSummary()

  const back = (
    <Link to={groupId ? `/teacher/groups/${groupId}?tab=tests` : '/teacher/groups'} className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline">
      <ChevronLeft className="size-4" aria-hidden />
      {group.data?.name ?? t('teacher.groups.back')}
    </Link>
  )

  if (test.error && !test.data)
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel>
          {isApiError(test.error) && (test.error.code === 'NOT_FOUND' || test.error.code === 'FORBIDDEN') ? (
            <p className="py-10 text-center text-sm text-slate-500">{t('teacher.tests.notFound')}</p>
          ) : (
            <QueryError error={test.error} onRetry={() => test.refetch()} />
          )}
        </Panel>
      </div>
    )
  if (!test.data)
    return (
      <div className="flex flex-col gap-4" aria-busy>
        {back}
        <div className="h-28 animate-pulse rounded-2xl bg-white/70" />
        <div className="h-64 animate-pulse rounded-2xl bg-white/70" />
      </div>
    )

  const x = test.data
  const questions = x.questions ?? []
  const rows = results.data ?? []
  const done = rows.filter((r): r is SubmittedResult => r.scorePct !== null && r.submittedAt !== null)
  const missing = rows.filter((r: TestResult) => r.scorePct === null)
  const avg = done.length ? Math.round(done.reduce((s, r) => s + r.scorePct, 0) / done.length) : null

  return (
    <div className="flex flex-col gap-4">
      {back}
      <Panel className="p-4 sm:p-5">
        <div className="flex items-start gap-2">
          <div className="flex min-w-0 flex-1 flex-wrap items-center gap-2">
            <h1 className="text-lg font-extrabold text-heading">{x.title}</h1>
            {x.isExam && <StatusBadge tone="indigo">{t('teacher.tests.exam')}</StatusBadge>}
            {x.sourceCourseId && <StatusBadge tone="slate">{t('teacher.tests.fromCourse')}</StatusBadge>}
          </div>
          <Button type="button" size="sm" variant="outline" onClick={() => setEditing(true)}>
            <Settings2 className="size-4" aria-hidden />
            {t('teacher.tests.settings.edit')}
          </Button>
        </div>
        <p className="mt-1 text-[11px] text-slate-500">
          {t('teacher.tests.questions', { count: questions.length })}
          {x.deadline ? ` · ${t('teacher.tests.until', { date: dates.dateTime(x.deadline) })}` : ` · ${t('teacher.tests.noDeadline')}`}
        </p>
        <p className="mt-0.5 text-[11px] text-slate-500">
          {summary(x)}
          {x.opensAt && ` · ${t('teacher.tests.settings.opensFrom', { date: dates.dayMonth(parseDay(x.opensAt)) })}`}
        </p>
        <p className="mt-1 text-xs font-semibold text-heading">
          {t('teacher.tests.submitted', { submitted: done.length, members: rows.length })}
          {avg !== null && ` · ${t('teacher.tests.avg', { pct: avg })}`}
        </p>
      </Panel>
      <Segmented
        label={t('teacher.tests.sections')}
        value={tab}
        options={[
          { value: 'results', label: t('teacher.tests.results') },
          { value: 'questions', label: t('teacher.tests.questionsTab') },
          { value: 'preview', label: t('teacher.tests.preview.tab') },
        ]}
        onChange={setTab}
      />
      {tab === 'preview' ? (
        <TestPreview questions={questions} />
      ) : tab === 'results' ? (
        <Results results={done} loading={!results.data} error={results.error} onRetry={() => results.refetch()} missing={missing.map(s => s.studentName)} dateTime={dates.dateTime} />
      ) : (
        <ol className="flex flex-col gap-3">
          {questions.map((q, i) => (
            <QuestionView key={i} q={q} n={i + 1} />
          ))}
        </ol>
      )}
      {editing && <TestSettingsDialog test={x} onClose={() => setEditing(false)} />}
    </div>
  )
}

function Results({ results, loading, error, onRetry, missing, dateTime }: { results: SubmittedResult[]; loading: boolean; error: unknown; onRetry: () => void; missing: string[]; dateTime: (iso: string) => string }) {
  const { t } = useTranslation()
  const [page, setPage] = useState(1)
  const sorted = [...results].sort((a, b) => b.scorePct - a.scorePct || a.studentName.localeCompare(b.studentName))
  return (
    <div className="flex flex-col gap-3">
      <Panel className="overflow-hidden">
        {error && loading ? (
          <QueryError error={error} onRetry={onRetry} />
        ) : loading ? (
          <ListSkeleton />
        ) : sorted.length === 0 ? (
          <ListEmpty text={t('teacher.tests.noResults')} />
        ) : (
          <>
            <ul className="divide-y divide-slate-100">
              {sorted.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(r => (
                <li key={r.studentId} className="flex items-center gap-3 px-4 py-3 sm:px-5">
                  <div className="min-w-0 flex-1">
                    <div className="truncate text-sm font-semibold text-heading">{r.studentName}</div>
                    <div className="text-[11px] text-slate-500">
                      {dateTime(r.submittedAt)}
                      {r.attempts > 1 && ` · ${t('teacher.tests.attemptsUsed', { count: r.attempts })}`}
                    </div>
                  </div>
                  {r.passed !== null && <StatusBadge tone={r.passed ? 'emerald' : 'rose'}>{r.passed ? t('teacher.tests.passedMark') : t('teacher.tests.failedMark')}</StatusBadge>}
                  <StatusBadge tone={tone(r.scorePct)}>{`${r.scorePct}%`}</StatusBadge>
                </li>
              ))}
            </ul>
            <Pager page={page} total={sorted.length} onPage={setPage} />
          </>
        )}
      </Panel>
      {missing.length > 0 && (
        <Panel className="p-4 sm:p-5">
          <h2 className="text-sm font-bold text-heading">{t('teacher.tests.missing', { count: missing.length })}</h2>
          <p className="mt-1 text-xs text-slate-600">{missing.join(', ')}</p>
        </Panel>
      )}
    </div>
  )
}

function QuestionView({ q, n }: { q: Question; n: number }) {
  const { t } = useTranslation()
  const right = q.type === 'multi' ? (q.correctMulti ?? []) : [q.correct]
  return (
    <li>
      <Panel className="p-4 sm:p-5">
        <div className="flex items-start justify-between gap-2">
          <h3 className="text-sm font-semibold text-heading">
            {n}. {q.text}
          </h3>
          <StatusBadge tone="slate">{t(`teacher.tests.types.${q.type || 'single'}`)}</StatusBadge>
        </div>
        {q.type === 'short' ? (
          <p className="mt-2 text-xs text-slate-600">{t('teacher.tests.accepted', { answers: (q.answers ?? []).join(', ') })}</p>
        ) : (
          <ul className="mt-2 flex flex-col gap-1.5">
            {(q.options ?? []).map((o, i) => {
              const ok = right.includes(i)
              return (
                <li key={i} className={cn('flex items-center gap-2 rounded-lg px-2.5 py-1.5 text-xs', ok ? 'bg-emerald-50 font-semibold text-emerald-800' : 'text-slate-600')}>
                  {ok ? <Check className="size-3.5 shrink-0" aria-label={t('teacher.tests.right')} /> : <span className="size-3.5 shrink-0" aria-hidden />}
                  {o}
                </li>
              )
            })}
          </ul>
        )}
      </Panel>
    </li>
  )
}
