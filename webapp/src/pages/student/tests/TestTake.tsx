/* Прохождение теста (LRN-PRN-030): вопросы с одним правильным вариантом, отправка после ответа на все вопросы и подтверждения,
   результат считает сервер. Уже сданный тест показывает прежний результат; пересдача заменяет его (сервер хранит последнюю попытку). */
import { ArrowLeft, CircleCheck } from 'lucide-react'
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
import { useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import { useMyTestQuery, useSubmitTestMutation } from '../api/studentApi'
import type { SubmitResult, TestDetail } from '../api/types'

export function TestTake() {
  const { t } = useTranslation()
  const id = Number(useParams().id)
  const valid = Number.isInteger(id) && id > 0
  const q = useMyTestQuery(id, { skip: !valid })
  const [result, setResult] = useState<SubmitResult | null>(null)
  const [taking, setTaking] = useState(false)

  const back = (
    <Link to="/student/tests" className="flex w-fit items-center gap-1.5 text-xs font-semibold text-brand hover:underline">
      <ArrowLeft className="size-3.5" aria-hidden />
      {t('student.test.back')}
    </Link>
  )

  let body
  if (!valid) body = <Panel><ListEmpty text={t('notFound.title')} /></Panel>
  else if (q.error && !q.data) body = <Panel><QueryError error={q.error} onRetry={() => q.refetch()} /></Panel>
  else if (!q.data) body = <Panel><ListSkeleton cards /></Panel>
  else if (result) body = <Result result={result} />
  else if (q.data.submittedAt && !taking) body = <Previous test={q.data} onRetake={() => setTaking(true)} />
  else if (q.data.questions.length === 0) body = <Panel><ListEmpty text={t('student.test.noQuestions')} /></Panel>
  else body = <Questions test={q.data} onDone={setResult} />

  return (
    <div className="flex flex-col gap-4">
      {back}
      {q.data && <h2 className="text-lg font-extrabold tracking-tight text-heading sm:text-xl">{q.data.title}</h2>}
      {body}
    </div>
  )
}

function Previous({ test, onRetake }: { test: TestDetail; onRetake: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  return (
    <Panel className="flex flex-col gap-3 p-5">
      <p className="text-base font-bold text-heading">{t('student.test.prevResult', { score: test.scorePct ?? 0 })}</p>
      <ProgressBar pct={test.scorePct ?? 0} barClassName="bg-brand" />
      {test.submittedAt && <p className="text-xs text-slate-500">{t('student.test.prevResultDate', { date: dates.dateTime(test.submittedAt) })}</p>}
      <Button size="lg" variant="outline" className="w-full sm:w-auto sm:self-start" onClick={onRetake} disabled={test.questions.length === 0}>
        {t('student.test.retake')}
      </Button>
    </Panel>
  )
}

function Result({ result }: { result: SubmitResult }) {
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
      <Button asChild size="lg" className="mt-2 w-full sm:w-auto">
        <Link to="/student/tests">{t('student.test.toList')}</Link>
      </Button>
    </Panel>
  )
}

function Questions({ test, onDone }: { test: TestDetail; onDone: (r: SubmitResult) => void }) {
  const { t } = useTranslation()
  const total = test.questions.length
  const [answers, setAnswers] = useState<(number | null)[]>(() => Array(total).fill(null))
  const [confirm, setConfirm] = useState(false)
  const [submit, submitting] = useSubmitTestMutation()
  const done = answers.filter(a => a !== null).length
  const complete = done === total

  const send = async () => {
    try {
      const r = await submit({ id: test.id, answers: answers.map(a => a ?? -1) }).unwrap()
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
        {test.questions.map((question, qi) => (
          <li key={qi}>
            <Panel className="p-4 sm:p-5">
              <fieldset>
                <legend className="mb-3">
                  <span className="block text-[11px] font-semibold text-slate-500">{t('student.test.question', { n: qi + 1, total })}</span>
                  <span className="mt-0.5 block text-sm font-semibold whitespace-pre-line text-heading">{question.text}</span>
                </legend>
                <div className="flex flex-col gap-2">
                  {question.options.map((option, oi) => {
                    const checked = answers[qi] === oi
                    return (
                      <label
                        key={oi}
                        className={cn(
                          'flex min-h-12 cursor-pointer items-center gap-3 rounded-xl border px-3 py-2.5 text-sm transition',
                          checked ? 'border-brand bg-brand-subtle ring-2 ring-brand/20' : 'border-slate-200 hover:border-brand/50',
                        )}
                      >
                        <input
                          type="radio"
                          name={`q-${qi}`}
                          checked={checked}
                          onChange={() => setAnswers(prev => prev.map((a, i) => (i === qi ? oi : a)))}
                          className="size-4 shrink-0 accent-brand"
                        />
                        <span className="min-w-0 text-heading">{option}</span>
                      </label>
                    )
                  })}
                </div>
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
              {test.submittedAt && ` ${t('student.test.confirmRetake', { score: test.scorePct ?? 0 })}`}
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
