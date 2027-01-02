/* Новое задание группе (LRN-TCH-050, BR-047, BR-058): название, описание, режим (онлайн-сдача или отметка преподавателя — после
   создания не меняется), срок по Душанбе (обязателен для онлайн-сдачи), «Принимать после срока», привязка к занятию. */
import { useMemo, useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { ChoiceCard } from '@/global/components/ChoiceCard'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { Select } from '@/global/components/Select'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { parseDay, useDates } from '@/lib/dates'
import { submitForm } from '@/lib/submit-form'
import { useCreateHomeworkMutation, useGroupLessonsQuery } from '../../api/teacherApi'
import type { HomeworkMode } from '../../api/types'
import { homeworkProblems, homeworkRequest, newHomeworkDraft, type HomeworkDraft } from '../../lib/homework'
import { dushanbeToday, shiftDay, useNow } from '../../lib/time'

const MODES: HomeworkMode[] = ['online', 'teacher_mark']

/** lessonId — задание сразу привязано к этому занятию (из итогов урока). */
export function HomeworkForm({ groupId, lessonId, onClose }: { groupId: number; lessonId?: number; onClose: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const [draft, setDraft] = useState<HomeworkDraft>(() => ({ ...newHomeworkDraft(), lessonId: lessonId ?? null }))
  const [errors, setErrors] = useState<Record<string, string>>({})
  const [create, { isLoading }] = useCreateHomeworkMutation()
  const today = dushanbeToday(useNow(60_000))
  const range = useMemo(() => ({ id: groupId, from: shiftDay(today, -30), to: shiftDay(today, 14) }), [groupId, today])
  const lessons = useGroupLessonsQuery(range)
  const stored = (lessons.data?.slots ?? []).filter(s => s.lessonId !== null)
  // исправленное поле больше не подсвечивается ошибкой
  const set = (patch: Partial<HomeworkDraft>) => {
    setDraft(d => ({ ...d, ...patch }))
    setErrors(e => Object.fromEntries(Object.entries(e).filter(([k]) => !(k in patch) && !(k === 'deadline' && 'mode' in patch))))
  }

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const problems = homeworkProblems(draft)
    const local = Object.fromEntries((Object.keys(problems) as (keyof typeof problems)[]).map(k => [k, t(`teacher.homework.form.errors.${k}`)]))
    setErrors(local)
    if (Object.keys(local).length > 0) return
    const ok = await submitForm(
      () => create({ groupId, ...homeworkRequest(draft) }).unwrap(),
      err => {
        if (!isApiError(err) || Object.keys(err.fields).length === 0) return false
        setErrors(Object.fromEntries(Object.keys(err.fields).map(k => [k, err.fields[k] || err.message])))
        return true
      },
      t('common.saveError'),
    )
    if (ok) {
      toast.success(t('teacher.homework.form.created'))
      onClose()
    }
  }

  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={t('teacher.homework.form.title')}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <Field label={t('teacher.homework.form.name')} htmlFor="hw-title" required error={errors.title}>
          <input {...fieldAria('hw-title', errors.title)} value={draft.title} onChange={e => set({ title: e.target.value })} maxLength={200} className={inputClass(errors.title)} />
        </Field>
        <Field label={t('teacher.homework.form.body')} htmlFor="hw-body" optional error={errors.body}>
          <textarea
            {...fieldAria('hw-body', errors.body)}
            value={draft.body}
            onChange={e => set({ body: e.target.value })}
            rows={4}
            maxLength={4000}
            className={`${inputClass(errors.body)} h-auto py-2`}
          />
        </Field>
        <div className="flex flex-col gap-1.5">
          <span className="text-[11px] font-semibold text-slate-600">{t('teacher.homework.form.mode')}</span>
          <div role="radiogroup" aria-label={t('teacher.homework.form.mode')} className="grid gap-2 sm:grid-cols-2">
            {MODES.map(m => (
              <ChoiceCard key={m} checked={draft.mode === m} onSelect={() => set({ mode: m })} title={t(`teacher.homework.mode.${m}`)}>
                <span className="mt-0.5 block text-[11px] text-slate-500">{t(`teacher.homework.form.modeHint.${m}`)}</span>
              </ChoiceCard>
            ))}
          </div>
          <p className="text-[11px] text-slate-500">{t('teacher.homework.form.modeFixed')}</p>
        </div>
        {draft.mode === 'online' && (
          <>
            <Field label={t('teacher.homework.form.deadline')} htmlFor="hw-deadline" required hint={t('teacher.homework.form.deadlineHint')} error={errors.deadline}>
              <input {...fieldAria('hw-deadline', errors.deadline, true)} type="datetime-local" value={draft.deadline} onChange={e => set({ deadline: e.target.value })} className={inputClass(errors.deadline)} />
            </Field>
            <label className="flex items-start gap-2 text-xs font-medium text-heading">
              <input type="checkbox" checked={draft.acceptLate} onChange={e => set({ acceptLate: e.target.checked })} className="mt-0.5 size-4 accent-brand" />
              <span>
                {t('teacher.homework.form.acceptLate')}
                <span className="block font-normal text-slate-500">{t('teacher.homework.form.acceptLateHint')}</span>
              </span>
            </label>
          </>
        )}
        <Field label={t('teacher.homework.form.lesson')} htmlFor="hw-lesson" optional error={errors.lessonId}>
          <Select id="hw-lesson" value={draft.lessonId ? String(draft.lessonId) : ''} onChange={v => set({ lessonId: v ? Number(v) : null })} size="md">
            <option value="">{t('teacher.tests.noLesson')}</option>
            {stored.map(s => (
              <option key={s.lessonId} value={String(s.lessonId)}>
                {`${dates.weekdayDay(parseDay(s.date))} · ${s.startTime}`}
              </option>
            ))}
          </Select>
        </Field>
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('teacher.homework.form.submit')} />
      </form>
    </FormDialog>
  )
}
