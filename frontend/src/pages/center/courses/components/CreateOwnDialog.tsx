/* Новый собственный курс: название, направление, описание. После создания — переход на страницу курса, где добавляется программа. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCreateOwnCourseMutation } from '../api/coursesApi'
import type { OwnCoursePayload } from '../api/types'
import { FormSelect } from '@/global/components/Select'

type Props = { open: boolean; centerId: number; search: string; directions: string[]; onClose: () => void }

export function CreateOwnDialog({ open, centerId, search, directions, onClose }: Props) {
  const { t } = useTranslation()
  const [create, { isLoading }] = useCreateOwnCourseMutation()
  return (
    <FormDialog open={open} busy={isLoading} onClose={onClose} title={t('centerCourses.own.createTitle')} text={t('centerCourses.own.createText')}>
      {open && <CreateForm centerId={centerId} search={search} directions={directions} busy={isLoading} create={create} onClose={onClose} />}
    </FormDialog>
  )
}

function CreateForm({ centerId, search, directions, busy, create, onClose }: Omit<Props, 'open'> & { busy: boolean; create: ReturnType<typeof useCreateOwnCourseMutation>[0] }) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const { control, register, handleSubmit, setError, clearErrors, formState } = useForm<OwnCoursePayload>({ defaultValues: { title: '', direction: directions[0] ?? '', description: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => create({ centerId, title: v.title.trim(), direction: v.direction, description: v.description.trim() }).unwrap(),
      err => applyServerErrors(err, setError, ['title', 'direction', 'description']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('centerCourses.own.created', { title: res.title }))
    onClose()
    navigate(`/center/courses/${res.id}${search}`)
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('marketplace.fields.title')} htmlFor="own-title" required error={e.title?.message}>
        <input className={inputClass(e.title)} {...fieldAria('own-title', e.title?.message)} {...register('title', { onChange: () => clearErrors('title') })} />
      </Field>
      <Field label={t('marketplace.fields.direction')} htmlFor="own-direction" required error={e.direction?.message}>
        <FormSelect control={control} name="direction" {...fieldAria('own-direction', e.direction?.message)} onValueChange={() => clearErrors('direction')}>
          {directions.map(d => (
            <option key={d} value={d}>
              {d}
            </option>
          ))}
        </FormSelect>
      </Field>
      <Field label={t('course.edit.description')} htmlFor="own-description" hint={t('course.edit.descriptionHint')} error={e.description?.message}>
        <textarea rows={4} className={inputClass(e.description)} {...fieldAria('own-description', e.description?.message, true)} {...register('description', { onChange: () => clearErrors('description') })} />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('centerCourses.own.create')} />
    </form>
  )
}
