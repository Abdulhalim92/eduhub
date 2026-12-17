/* Увольнение сотрудника: причина обязательна (не короче 5 символов — проверяет сервер). Место по лимиту освобождается,
   доступ закрывается, логин освобождается; запись в журнал аудита (CTR-STF-010, критерии 3–4, 9). */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useRemoveStaffMutation } from '../api/staffApi'

export type DismissTarget = { centerId: number; id: number; name: string }

export function DismissDialog({ target, onClose }: { target: DismissTarget | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [remove, { isLoading }] = useRemoveStaffMutation()
  return (
    <FormDialog open={!!target} busy={isLoading} onClose={onClose} title={t('staff.dismiss.title')} text={target?.name}>
      {target && <DismissForm key={target.id} target={target} busy={isLoading} remove={remove} onClose={onClose} />}
    </FormDialog>
  )
}

function DismissForm({ target, busy, remove, onClose }: { target: DismissTarget; busy: boolean; remove: ReturnType<typeof useRemoveStaffMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const error = formState.errors.reason?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => remove({ ...target, reason: v.reason.trim() }).unwrap(), err => applyServerErrors(err, setError, ['reason']), t('common.saveError'))
    if (!res) return
    toast.success(t('staff.dismiss.done', { name: target.name }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-amber-200 bg-amber-50 p-3 text-[11px] leading-relaxed text-amber-900">{t('staff.dismiss.note')}</p>
      <Field label={t('users.reason')} htmlFor="stf-reason" required error={error}>
        <textarea
          rows={2}
          autoFocus
          placeholder={t('staff.dismiss.placeholder')}
          className={inputClass(error)}
          {...fieldAria('stf-reason', error)}
          {...register('reason', { onChange: () => clearErrors('reason') })}
        />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} danger submit={t('staff.dismiss.submit')} />
    </form>
  )
}
