/* Конструктор теста группы (LRN-TCH-030, BR-048), по образцу quiz_builder_screen.dart: название, «Экзамен», привязка к занятию,
   настройки выдачи (дата открытия, срок, попытки, проходной балл) и вопросы только с автопроверкой. Ручной проверки ответов нет: балл считает сервер при отправке попытки.
   Адрес: /teacher/tests/new?groupId=… — после создания открывается тест. */
import { ChevronLeft, Plus } from 'lucide-react'
import { useMemo, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate, useSearchParams } from 'react-router'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { Panel } from '@/global/components/Panel'
import { Select } from '@/global/components/Select'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { parseDay, useDates } from '@/lib/dates'
import { useCreateTestMutation, useGroupLessonsQuery, useTeacherGroupQuery } from '../api/teacherApi'
import { draftProblem, newDraft, newQuestion, type TestDraft, toRequest } from '../lib/testDraft'
import { dushanbeToday, shiftDay, useNow } from '../lib/time'
import { newSettings, type SettingsDraft, settingsProblem, toSettings } from '../lib/testSettings'
import { QuestionEditor } from './components/QuestionEditor'
import { SettingsFields } from './components/SettingsFields'

const MAX_QUESTIONS = 50

export function TestBuilder() {
  const { t } = useTranslation()
  const dates = useDates()
  const navigate = useNavigate()
  const groupId = Number(useSearchParams()[0].get('groupId'))
  const valid = Number.isInteger(groupId) && groupId > 0
  const group = useTeacherGroupQuery(groupId, { skip: !valid })
  const today = dushanbeToday(useNow(60_000))
  const range = useMemo(() => ({ id: groupId, from: shiftDay(today, -30), to: shiftDay(today, 14) }), [groupId, today])
  const lessons = useGroupLessonsQuery(range, { skip: !valid })
  const [create, { isLoading }] = useCreateTestMutation()
  const [draft, setDraft] = useState<TestDraft>(newDraft)
  const [settings, setSettings] = useState<SettingsDraft>(newSettings)
  const [tried, setTried] = useState(false)
  const [serverField, setServerField] = useState<{ field: string; message: string } | null>(null)

  const back = valid ? `/teacher/groups/${groupId}?tab=tests` : '/teacher/groups'
  const stored = (lessons.data?.slots ?? []).filter(s => s.lessonId !== null)
  const problem = draftProblem(draft)
  const titleError = tried && problem === 'title' ? t('teacher.tests.problem.title') : serverField?.field === 'title' ? serverField.message : undefined
  const set = (patch: Partial<TestDraft>) => setDraft(d => ({ ...d, ...patch }))

  const submit = async (e: React.FormEvent) => {
    e.preventDefault()
    setTried(true)
    setServerField(null)
    if (problem || settingsProblem(settings) || !valid) return
    try {
      const test = await create(toRequest(groupId, draft, toSettings(settings))).unwrap()
      toast.success(t('teacher.tests.created'))
      navigate(`/teacher/tests/${test.id}`, { replace: true })
    } catch (err) {
      const field = isApiError(err) ? Object.keys(err.fields)[0] : undefined
      if (field && isApiError(err)) setServerField({ field, message: err.message })
      else toast.error(errorMessage(err, t('common.saveError')))
    }
  }

  if (!valid) return <p className="py-10 text-center text-sm text-slate-500">{t('teacher.groups.notAvailable')}</p>

  return (
    <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
      <Link to={back} className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline">
        <ChevronLeft className="size-4" aria-hidden />
        {group.data?.name ?? t('teacher.groups.back')}
      </Link>
      <h1 className="text-lg font-extrabold text-heading">{t('teacher.tests.newTitle')}</h1>
      <p className="-mt-2 text-xs text-slate-500">{t('teacher.tests.autoOnly')}</p>

      <Panel className="flex flex-col gap-3 p-4 sm:p-5">
        <Field label={t('teacher.tests.title')} htmlFor="test-title" required error={titleError}>
          <input
            {...fieldAria('test-title', titleError)}
            value={draft.title}
            maxLength={120}
            placeholder={t('teacher.tests.titlePlaceholder')}
            onChange={e => set({ title: e.target.value })}
            className={inputClass(titleError)}
          />
        </Field>
        <Field label={t('teacher.tests.lesson')} htmlFor="test-lesson" optional error={serverField?.field === 'lessonId' ? serverField.message : undefined}>
          <Select id="test-lesson" value={draft.lessonId ? String(draft.lessonId) : ''} onChange={v => set({ lessonId: v ? Number(v) : null })} size="md">
            <option value="">{t('teacher.tests.noLesson')}</option>
            {stored.map(s => (
              <option key={s.lessonId} value={String(s.lessonId)}>
                {`${dates.weekdayDay(parseDay(s.date))} · ${s.startTime}`}
              </option>
            ))}
          </Select>
        </Field>
        <label className="flex items-center gap-2 text-xs font-medium text-heading">
          <input type="checkbox" checked={draft.isExam} onChange={e => set({ isExam: e.target.checked })} className="size-4 accent-brand" />
          {t('teacher.tests.isExam')}
        </label>
        <p className="-mt-1 text-[11px] text-slate-400">{t('teacher.tests.isExamHint')}</p>
      </Panel>

      <Panel className="flex flex-col gap-3 p-4 sm:p-5">
        <h2 className="text-sm font-bold text-heading">{t('teacher.tests.settings.title')}</h2>
        <SettingsFields idPrefix="test" value={settings} onChange={p => setSettings(s => ({ ...s, ...p }))} showProblems={tried} serverError={serverField} />
      </Panel>

      {draft.questions.map((q, i) => (
        <QuestionEditor
          key={q.key}
          q={q}
          index={i}
          count={draft.questions.length}
          showProblems={tried}
          onChange={nq => set({ questions: draft.questions.map(x => (x.key === q.key ? nq : x)) })}
          onRemove={() => set({ questions: draft.questions.filter(x => x.key !== q.key) })}
          onMove={dir => {
            const qs = [...draft.questions]
            const j = i + dir
            ;[qs[i], qs[j]] = [qs[j], qs[i]]
            set({ questions: qs })
          }}
        />
      ))}
      {draft.questions.length < MAX_QUESTIONS && (
        <Button type="button" variant="outline" size="lg" onClick={() => set({ questions: [...draft.questions, newQuestion(draft.questions.at(-1)?.type)] })}>
          <Plus className="size-4" aria-hidden />
          {t('teacher.tests.addQuestion')}
        </Button>
      )}
      {serverField && serverField.field === 'questions' && (
        <p role="alert" className="text-xs text-rose-600">
          {serverField.message}
        </p>
      )}
      {tried && problem === 'question' && (
        <p role="alert" className="text-xs text-rose-600">
          {t('teacher.tests.problem.fixQuestions')}
        </p>
      )}
      <div className="sticky bottom-20 z-10 lg:bottom-4">
        <Panel className="p-2 shadow-md">
          <Button type="submit" size="lg" className="w-full" disabled={isLoading}>
            {isLoading ? t('common.saving') : t('teacher.tests.create', { count: draft.questions.length })}
          </Button>
        </Panel>
      </div>
    </form>
  )
}
