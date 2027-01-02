/* Банк вопросов теста курса (BR-066): 1–100 вопросов с автопроверкой и режим набора — все вопросы или случайные N на каждую
   попытку. Правка меняет только курс: тесты, уже выданные группам, — копии и не меняются. Адрес:
   /teacher/materials/courses/:id/quiz/:matid; у курса только для просмотра — вопросы без правки. */
import { ChevronLeft, Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useCourseQuery, useEditProgramMutation } from '../api/teacherApi'
import type { CourseContent, CourseMaterial } from '../api/types'
import { fromQuestion, newQuestion, questionProblem, toQuestion, type DraftQuestion } from '../lib/testDraft'
import { QuestionEditor } from '../tests/components/QuestionEditor'

const MAX_BANK = 100

function findMaterial(content: CourseContent | null, id: number): CourseMaterial | undefined {
  for (const m of content?.modules ?? []) for (const l of m.lessons ?? []) for (const mat of l.materials ?? []) if (mat.id === id) return mat
  return undefined
}

export function CourseQuiz() {
  const { t } = useTranslation()
  const params = useParams()
  const id = Number(params.id)
  const matId = Number(params.matid)
  const q = useCourseQuery(id, { skip: !Number.isFinite(id) })
  const back = (
    <Link to={`/teacher/materials/courses/${id}`} className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline">
      <ChevronLeft className="size-4" aria-hidden />
      {q.data?.course.title ?? t('teacher.groups.back')}
    </Link>
  )
  const mat = q.data ? findMaterial(q.data.content, matId) : undefined

  let body
  if (q.error && !q.data) body = <Panel><QueryError error={q.error} onRetry={() => q.refetch()} /></Panel>
  else if (!q.data) body = <div className="h-64 animate-pulse rounded-2xl bg-white/70" aria-busy />
  else if (!mat || mat.type !== 'test') body = <Panel><p className="py-10 text-center text-sm text-slate-500">{t('teacher.courseQuiz.notFound')}</p></Panel>
  // key: после сохранения страница курса перезагружается — редактор начинается с сохранённого банка
  else body = <Editor key={JSON.stringify(mat.quiz ?? null)} courseId={id} mat={mat} canEdit={q.data.canEdit} />

  return (
    <div className="flex flex-col gap-4">
      {back}
      {body}
    </div>
  )
}

function Editor({ courseId, mat, canEdit }: { courseId: number; mat: CourseMaterial; canEdit: boolean }) {
  const { t } = useTranslation()
  const [questions, setQuestions] = useState<DraftQuestion[]>(() => (mat.quiz?.questions.length ? mat.quiz.questions.map(fromQuestion) : [newQuestion()]))
  const [random, setRandom] = useState(Boolean(mat.quiz?.drawCount))
  const [draw, setDraw] = useState(mat.quiz?.drawCount ? String(mat.quiz.drawCount) : '')
  const [tried, setTried] = useState(false)
  const [serverError, setServerError] = useState<string | null>(null)
  const [edit, { isLoading }] = useEditProgramMutation()

  const n = Number(draw)
  const drawError = random && (!Number.isInteger(n) || n < 1 || n > questions.length) ? t('teacher.courseQuiz.drawError', { max: questions.length }) : undefined
  const problem = questions.length === 0 || questions.some(x => questionProblem(x)) || Boolean(drawError)

  const save = async (e: React.FormEvent) => {
    e.preventDefault()
    setTried(true)
    setServerError(null)
    if (problem) return
    try {
      await edit({ id: courseId, method: 'PUT', path: `materials/${mat.id}/quiz`, body: { questions: questions.map(toQuestion), drawCount: random ? n : null } }).unwrap()
      toast.success(t('teacher.courseQuiz.saved'))
    } catch (err) {
      if (isApiError(err) && Object.keys(err.fields).length) setServerError(err.message)
      else toast.error(errorMessage(err, t('common.saveError')))
    }
  }

  return (
    <form onSubmit={save} className="flex flex-col gap-4" noValidate>
      <div>
        <h1 className="text-lg font-extrabold text-heading">{mat.name}</h1>
        <p className="mt-1 text-xs text-slate-500">{t('teacher.courseQuiz.hint')}</p>
        {!canEdit && <p className="mt-1 text-[11px] text-slate-500">{t('teacher.courses.readOnly')}</p>}
      </div>
      <Panel className="flex flex-col gap-3 p-4 sm:p-5">
        <h2 className="text-sm font-bold text-heading">{t('teacher.courseQuiz.mode')}</h2>
        <Segmented
          label={t('teacher.courseQuiz.mode')}
          value={random ? 'random' : 'all'}
          options={[
            { value: 'all', label: t('teacher.courseQuiz.all') },
            { value: 'random', label: t('teacher.courseQuiz.random') },
          ]}
          onChange={v => canEdit && setRandom(v === 'random')}
        />
        {random && (
          <Field label={t('teacher.courseQuiz.drawCount')} htmlFor="quiz-draw" hint={t('teacher.courseQuiz.drawHint', { count: questions.length })} error={tried ? drawError : undefined}>
            <input
              {...fieldAria('quiz-draw', tried ? drawError : undefined, true)}
              type="number"
              inputMode="numeric"
              min={1}
              max={questions.length}
              value={draw}
              disabled={!canEdit}
              onChange={e => setDraw(e.target.value)}
              className={inputClass(tried ? drawError : undefined)}
            />
          </Field>
        )}
      </Panel>
      <fieldset disabled={!canEdit} className="flex flex-col gap-4">
        {questions.map((x, i) => (
          <QuestionEditor
            key={x.key}
            q={x}
            index={i}
            count={questions.length}
            showProblems={tried}
            onChange={nq => setQuestions(qs => qs.map(y => (y.key === x.key ? nq : y)))}
            onRemove={() => setQuestions(qs => qs.filter(y => y.key !== x.key))}
            onMove={dir => {
              const qs = [...questions]
              const j = i + dir
              ;[qs[i], qs[j]] = [qs[j], qs[i]]
              setQuestions(qs)
            }}
          />
        ))}
      </fieldset>
      {canEdit && questions.length < MAX_BANK && (
        <Button type="button" variant="outline" size="lg" onClick={() => setQuestions(qs => [...qs, newQuestion(qs.at(-1)?.type)])}>
          <Plus className="size-4" aria-hidden />
          {t('teacher.tests.addQuestion')}
        </Button>
      )}
      {(serverError || (tried && problem && !drawError)) && (
        <p role="alert" className="text-xs text-rose-600">
          {serverError ?? t('teacher.tests.problem.fixQuestions')}
        </p>
      )}
      {canEdit && (
        <div className="sticky bottom-20 z-10 lg:bottom-4">
          <Panel className="p-2 shadow-md">
            <Button type="submit" size="lg" className="w-full" disabled={isLoading}>
              {isLoading ? t('common.saving') : t('teacher.courseQuiz.save', { count: questions.length })}
            </Button>
          </Panel>
        </div>
      )}
    </form>
  )
}
