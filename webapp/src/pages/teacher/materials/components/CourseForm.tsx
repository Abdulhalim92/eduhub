/* Новый личный курс или правка названия, направления и описания (LRN-TCH-030). Название уникально среди «Моих курсов»:
   повтор сервер возвращает ошибкой поля title. */
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { Select } from '@/global/components/Select'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { submitForm } from '@/lib/submit-form'
import { useCreateCourseMutation, useUpdateCourseMutation } from '../../api/teacherApi'
import type { CourseCard } from '../../api/types'
import { courseProblems, DIRECTIONS, type CourseDraft } from '../../lib/courses'

type Props = { course?: CourseCard; onClose: () => void; onCreated?: (id: number) => void }

export function CourseForm({ course, onClose, onCreated }: Props) {
  const { t } = useTranslation()
  const [draft, setDraft] = useState<CourseDraft>({ title: course?.title ?? '', direction: course?.direction ?? '', description: course?.description ?? '' })
  const [errors, setErrors] = useState<Record<string, string>>({})
  const [create, createState] = useCreateCourseMutation()
  const [update, updateState] = useUpdateCourseMutation()
  const busy = createState.isLoading || updateState.isLoading
  const set = (patch: Partial<CourseDraft>) => {
    setDraft(d => ({ ...d, ...patch }))
    setErrors(e => Object.fromEntries(Object.entries(e).filter(([k]) => !(k in patch))))
  }

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const local = Object.fromEntries((Object.keys(courseProblems(draft)) as ('title' | 'direction' | 'description')[]).map(k => [k, t(`teacher.courses.form.errors.${k}`)]))
    setErrors(local)
    if (Object.keys(local).length > 0) return
    const body = { title: draft.title.trim(), direction: draft.direction, description: draft.description.trim() }
    // submitForm возвращает результат запроса (undefined — ошибка): id курса нужен для перехода на его страницу
    const savedId = await submitForm(
      async () => (course ? (await update({ id: course.id, ...body }).unwrap()).course.id : (await create(body).unwrap()).id),
      err => {
        if (!isApiError(err) || Object.keys(err.fields).length === 0) return false
        setErrors(Object.fromEntries(Object.keys(err.fields).map(k => [k, err.fields[k] || err.message])))
        return true
      },
      t('common.saveError'),
    )
    if (savedId === undefined) return
    toast.success(course ? t('teacher.courses.form.saved') : t('teacher.courses.form.created'))
    onClose()
    if (!course) onCreated?.(savedId)
  }

  return (
    <FormDialog open busy={busy} onClose={onClose} title={course ? t('teacher.courses.form.editTitle') : t('teacher.courses.form.newTitle')}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <Field label={t('teacher.courses.form.name')} htmlFor="course-title" required error={errors.title}>
          <input {...fieldAria('course-title', errors.title)} value={draft.title} onChange={e => set({ title: e.target.value })} maxLength={80} className={inputClass(errors.title)} />
        </Field>
        <Field label={t('teacher.courses.form.direction')} htmlFor="course-direction" required error={errors.direction}>
          <Select id="course-direction" value={draft.direction} onChange={v => set({ direction: v })} placeholder={t('teacher.courses.form.pickDirection')} size="md">
            {DIRECTIONS.map(d => (
              <option key={d} value={d}>
                {d}
              </option>
            ))}
          </Select>
        </Field>
        <Field label={t('teacher.courses.form.description')} htmlFor="course-description" optional error={errors.description}>
          <textarea
            {...fieldAria('course-description', errors.description)}
            value={draft.description}
            onChange={e => set({ description: e.target.value })}
            rows={4}
            maxLength={600}
            className={`${inputClass(errors.description)} h-auto py-2`}
          />
        </Field>
        <FormFooter busy={busy} onCancel={onClose} submit={course ? t('teacher.courses.form.save') : t('teacher.courses.form.create')} />
      </form>
    </FormDialog>
  )
}
