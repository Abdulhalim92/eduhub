/* Прохождение теста (LRN-PRN-030, BR-048): вопросы «один вариант», «несколько вариантов» и «короткий ответ»; отправка после ответа
   на все вопросы и подтверждения, балл считает сервер. Попыток может быть несколько: в журнал идёт лучший результат. У теста со
   случайным набором (BR-066) вопросы выдаёт сервер при начале попытки; незавершённая попытка продолжается с теми же вопросами.
   Если сервер ответил 409 (попытки кончились или срок прошёл), тест перезагружается и показывает своё состояние. */
import { ArrowLeft, CircleCheck, RotateCcw } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import {
  AlertDialog,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from '@/components/ui/alert-dialog'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Panel } from '@/global/components/Panel'
import { ProgressBar } from '@/global/components/ProgressBar'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { inputClass } from '@/global/components/form-styles'
import { useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import { useMyTestQuery, useStartAttemptMutation, useSubmitTestMutation } from '../api/studentApi'
import type { StudentQuestion, SubmitAnswer, SubmitResult, TestAttemptsInfo, TestDetail } from '../api/types'
import { emptyAnswer, isAnswered, toggleOption, toPayload } from '../lib/testAnswers'

/** Сколько попыток осталось; Infinity — без ограничений. */
const attemptsLeft = (x: TestAttemptsInfo) => (x.maxAttempts === 0 ? Infinity : Math.max(x.maxAttempts - x.attemptsUsed, 0))
const expired = (x: TestAttemptsInfo) => Boolean(x.deadline && Date.parse(x.deadline) < Date.now())

export function TestTake() {
  const { t } = useTranslation()
  const id = Number(useParams().id)
  const valid = Number.isInteger(id) && id > 0
  const q = useMyTestQuery(id, { skip: !valid })
  const [result, setResult] = useState<SubmitResult | null>(null)
  const [retake, setRetake] = useState(false)

  const back = (
    <Link to="/student/tests" className="flex w-fit items-center gap-1.5 text-xs font-semibold text-brand hover:underline">
      <ArrowLeft className="size-3.5" aria-hidden />
      {t('student.test.back')}
    </Link>
  )
  const done = (r: SubmitResult) => {
    setRetake(false)
    setResult(r)
  }

  let body
  const x = q.data
  if (!valid) body = <Panel><ListEmpty text={t('notFound.title')} /></Panel>
  else if (q.error && !x) body = <Panel><QueryError error={q.error} onRetry={() => q.refetch()} /></Panel>
  else if (!x) body = <Panel><ListSkeleton cards /></Panel>
  else if (result) body = <Result result={result} canRetry={!expired(x) && (result.attemptsLeft === null || result.attemptsLeft > 0)} onRetry={() => { setResult(null); setRetake(true) }} />
  else if (x.attempt) body = <Questions key={x.attempt.id} testId={x.id} attemptId={x.attempt.id} questions={x.attempt.questions} onDone={done} />
  else if (x.submittedAt && !retake) body = <Previous test={x} onRetry={() => setRetake(true)} />
  else if (x.drawCount) body = <Start test={x} />
  else if (x.questions.length === 0) body = <Panel><ListEmpty text={t('student.test.noQuestions')} /></Panel>
  else body = <Questions key={`all-${x.attemptsUsed}`} testId={x.id} attemptId={null} questions={x.questions} onDone={done} />

  return (
    <div className="flex flex-col gap-4">
      {back}
      {x && <h2 className="text-lg font-extrabold tracking-tight text-heading sm:text-xl">{x.title}</h2>}
      {x && !result && <AttemptsNote test={x} />}
      {body}
    </div>
  )
}

/** Попытки и проходной балл одной строкой. */
function AttemptsNote({ test }: { test: TestDetail }) {
  const { t } = useTranslation()
  const left = attemptsLeft(test)
  const parts = [
    test.maxAttempts === 0 ? t('student.test.attemptsUnlimited') : test.maxAttempts > 1 && t('student.test.attemptsLeft', { left, total: test.maxAttempts }),
    test.passPct !== null && t('student.test.passPct', { pct: test.passPct }),
  ].filter(Boolean)
  if (parts.length === 0) return null
  return <p className="-mt-2 text-xs text-slate-500">{parts.join(' · ')}</p>
}

/** Тест со случайным набором: вопросы выдаются при начале попытки. */
function Start({ test }: { test: TestDetail }) {
  const { t } = useTranslation()
  const [start, { isLoading }] = useStartAttemptMutation()
  const go = async () => {
    try {
      await start(test.id).unwrap() // тест перезагрузится с незавершённой попыткой
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }
  return (
    <Panel className="flex flex-col items-start gap-3 p-5">
      <p className="text-sm text-heading">{t('student.test.drawInfo', { count: test.drawCount ?? 0 })}</p>
      <p className="text-xs text-slate-500">{t('student.test.startHint')}</p>
      <Button size="lg" className="w-full sm:w-auto" disabled={isLoading} onClick={go}>
        {t('student.test.startAttempt')}
      </Button>
    </Panel>
  )
}

function PassBadge({ passed }: { passed: boolean | null }) {
  const { t } = useTranslation()
  if (passed === null) return null
  return <StatusBadge tone={passed ? 'emerald' : 'rose'}>{passed ? t('student.test.passed') : t('student.test.failed')}</StatusBadge>
}

function Previous({ test, onRetry }: { test: TestDetail; onRetry: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const canRetry = attemptsLeft(test) > 0 && !expired(test)
  return (
    <Panel className="flex flex-col gap-3 p-5">
      <div className="flex flex-wrap items-center gap-2">
        <p className="text-base font-bold text-heading">{t('student.test.prevResult', { score: test.scorePct ?? 0 })}</p>
        <PassBadge passed={test.passed} />
      </div>
      <ProgressBar pct={test.scorePct ?? 0} barClassName="bg-brand" />
      {test.submittedAt && <p className="text-xs text-slate-500">{t('student.test.prevResultDate', { date: dates.dateTime(test.submittedAt) })}</p>}
      {canRetry ? (
        <Button size="lg" variant="outline" className="w-full sm:w-auto sm:self-start" onClick={onRetry}>
          <RotateCcw className="size-4" aria-hidden />
          {t('student.test.retry')}
        </Button>
      ) : (
        <p className="text-xs text-slate-500">{test.maxAttempts === 1 ? t('student.test.oneAttempt') : expired(test) ? t('student.test.expired') : t('student.test.noAttempts')}</p>
      )}
    </Panel>
  )
}

function Result({ result, canRetry, onRetry }: { result: SubmitResult; canRetry: boolean; onRetry: () => void }) {
  const { t } = useTranslation()
  return (
    <Panel className="flex flex-col items-center gap-3 p-6 text-center">
      <CircleCheck className="size-12 text-emerald-500" aria-hidden />
      <p role="status" className="text-2xl font-extrabold text-heading">
        {t('student.test.result', { score: result.scorePct })}
      </p>
      <p className="text-sm text-slate-500">{t('student.test.resultText', { correct: result.correct, total: result.total })}</p>
      <div className="w-full max-w-xs">
        <ProgressBar pct={result.scorePct} barClassName="bg-emerald-500" />
      </div>
      <div className="flex flex-wrap items-center justify-center gap-2">
        {result.bestPct !== result.scorePct && <p className="text-xs font-semibold text-heading">{t('student.test.best', { score: result.bestPct })}</p>}
        <PassBadge passed={result.passed} />
      </div>
      {result.attemptsLeft !== null && (
        <p className="text-xs text-slate-500">{result.attemptsLeft > 0 ? t('student.test.attemptsLeftShort', { count: result.attemptsLeft }) : t('student.test.noAttempts')}</p>
      )}
      <div className="mt-2 flex w-full flex-col gap-2 sm:w-auto sm:flex-row">
        {canRetry && (
          <Button size="lg" variant="outline" onClick={onRetry}>
            <RotateCcw className="size-4" aria-hidden />
            {t('student.test.retry')}
          </Button>
        )}
        <Button asChild size="lg">
          <Link to="/student/tests">{t('student.test.toList')}</Link>
        </Button>
      </div>
    </Panel>
  )
}

type QuestionsProps = { testId: number; attemptId: number | null; questions: StudentQuestion[]; onDone: (r: SubmitResult) => void }

function Questions({ testId, attemptId, questions, onDone }: QuestionsProps) {
  const { t } = useTranslation()
  const total = questions.length
  const [answers, setAnswers] = useState<SubmitAnswer[]>(() => questions.map(q => emptyAnswer(q.type)))
  const [confirm, setConfirm] = useState(false)
  const [submit, submitting] = useSubmitTestMutation()
  const done = answers.filter(isAnswered).length
  const setAnswer = (qi: number, a: SubmitAnswer) => setAnswers(prev => prev.map((x, i) => (i === qi ? a : x)))
  const complete = done === total

  const send = async () => {
    try {
      const r = await submit({ id: testId, attemptId, answers: toPayload(answers) }).unwrap()
      setConfirm(false)
      onDone(r)
    } catch (e) {
      setConfirm(false)
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <>
      <ol className="flex flex-col gap-3">
        {questions.map((question, qi) => (
          <li key={qi}>
            <Panel className="p-4 sm:p-5">
              <fieldset>
                <legend className="mb-3">
                  <span className="block text-[11px] font-semibold text-slate-500">{t('student.test.question', { n: qi + 1, total })}</span>
                  <span className="mt-0.5 block text-sm font-semibold whitespace-pre-line text-heading">{question.text}</span>
                </legend>
                {question.type === 'short' ? (
                  <input
                    value={typeof answers[qi] === 'string' ? (answers[qi] as string) : ''}
                    onChange={e => setAnswer(qi, e.target.value)}
                    maxLength={200}
                    autoComplete="off"
                    aria-label={t('student.test.shortLabel')}
                    placeholder={t('student.test.shortPlaceholder')}
                    className={inputClass()}
                  />
                ) : (
                  <div className="flex flex-col gap-2">
                    {question.type === 'multi' && <p className="text-[11px] text-slate-500">{t('student.test.multiHint')}</p>}
                    {(question.options ?? []).map((option, oi) => {
                      const a = answers[qi]
                      const multi = question.type === 'multi'
                      const checked = multi ? Array.isArray(a) && a.includes(oi) : a === oi
                      return (
                        <label
                          key={oi}
                          className={cn(
                            'flex min-h-12 cursor-pointer items-center gap-3 rounded-xl border px-3 py-2.5 text-sm transition',
                            checked ? 'border-brand bg-brand-subtle ring-2 ring-brand/20' : 'border-slate-200 hover:border-brand/50',
                          )}
                        >
                          <input
                            type={multi ? 'checkbox' : 'radio'}
                            name={`q-${qi}`}
                            checked={checked}
                            onChange={() => setAnswer(qi, multi ? toggleOption(a, oi) : oi)}
                            className="size-4 shrink-0 accent-brand"
                          />
                          <span className="min-w-0 text-heading">{option}</span>
                        </label>
                      )
                    })}
                  </div>
                )}
              </fieldset>
            </Panel>
          </li>
        ))}
      </ol>

      {/* над нижним меню телефона: прогресс и отправка всегда под рукой */}
      <div className="sticky bottom-20 z-10 lg:bottom-4">
        <Panel className="flex flex-col gap-2 p-3 shadow-md sm:flex-row sm:items-center sm:justify-between sm:p-4">
          <div className="min-w-0 flex-1">
            <p className="text-xs font-semibold text-heading">{t('student.test.answered', { done, total })}</p>
            {!complete && <p className="text-[11px] text-slate-500">{t('student.test.answerAll')}</p>}
          </div>
          <Button size="lg" className="w-full sm:w-auto" disabled={!complete || submitting.isLoading} onClick={() => setConfirm(true)}>
            {t('student.test.submit')}
          </Button>
        </Panel>
      </div>

      <AlertDialog open={confirm} onOpenChange={o => !submitting.isLoading && setConfirm(o)}>
        <AlertDialogContent>
          <AlertDialogHeader>
            <AlertDialogTitle>{t('student.test.confirmTitle')}</AlertDialogTitle>
            <AlertDialogDescription>
              {t('student.test.confirmText')}
            </AlertDialogDescription>
          </AlertDialogHeader>
          <AlertDialogFooter>
            <AlertDialogCancel disabled={submitting.isLoading}>{t('common.cancel')}</AlertDialogCancel>
            {/* не AlertDialogAction: он закрыл бы окно до ответа сервера */}
            <Button onClick={send} disabled={submitting.isLoading}>
              {submitting.isLoading ? t('student.test.submitting') : t('student.test.send')}
            </Button>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </>
  )
}
