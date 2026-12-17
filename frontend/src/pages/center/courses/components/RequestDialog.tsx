/* Заявка на курс каталога с необязательным комментарием (PLT-MKT-060). Дубль открытой заявки, уже купленный курс,
   заблокированный центр — отказ сервера. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCreateRequestMutation } from '../api/coursesApi'
import type { CatalogCourse } from '../api/types'

export function RequestDialog({ course, centerId, onClose }: { course: CatalogCourse | null; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [create, { isLoading }] = useCreateRequestMutation()
  return (
    <FormDialog open={!!course} busy={isLoading} onClose={onClose} title={t('centerCourses.request.title')} text={course?.title}>
      {course && <RequestForm key={course.id} course={course} centerId={centerId} busy={isLoading} create={create} onClose={onClose} />}
    </FormDialog>
  )
}

function RequestForm({ course, centerId, busy, create, onClose }: { course: CatalogCourse; centerId: number; busy: boolean; create: ReturnType<typeof useCreateRequestMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { note: '' } })
  const error = formState.errors.note?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => create({ centerId, courseId: course.id, note: v.note.trim() }).unwrap(), e => applyServerErrors(e, setError, ['note']), t('common.saveError'))
    if (!res) return
    toast.success(t('centerCourses.request.done', { title: course.title }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">{t('centerCourses.request.note')}</p>
      <Field label={t('centerCourses.request.comment')} htmlFor="req-note" optional error={error}>
        <textarea rows={2} placeholder={t('centerCourses.request.placeholder')} className={inputClass(error)} {...fieldAria('req-note', error)} {...register('note', { onChange: () => clearErrors('note') })} />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('centerCourses.request.submit')} />
    </form>
  )
}
