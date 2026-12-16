/* Окно входа в режим поддержки: причина обязательна (не короче 5 символов — проверяет сервер), вход пишется в журнал аудита. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useEnterSupportMutation } from './api/supportApi'
import { supportUrl, type SupportTarget } from './use-enter-support'

export function SupportEnterDialog({ center, onClose }: { center: SupportTarget | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [enter, { isLoading }] = useEnterSupportMutation()
  return (
    <FormDialog open={!!center} busy={isLoading} onClose={onClose} title={t('support.dialogTitle')} text={center?.name}>
      {center && <ReasonForm key={center.id} center={center} busy={isLoading} enter={enter} onClose={onClose} />}
    </FormDialog>
  )
}

function ReasonForm({ center, busy, enter, onClose }: { center: SupportTarget; busy: boolean; enter: ReturnType<typeof useEnterSupportMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const error = formState.errors.reason?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => enter({ centerId: center.id, reason: v.reason.trim() }).unwrap(), e => applyServerErrors(e, setError, ['reason']), t('support.failed'))
    if (!res) return
    onClose()
    navigate(supportUrl(center.id))
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-amber-200 bg-amber-50 p-3 text-[11px] leading-relaxed text-amber-900">{t('support.note')}</p>
      <Field label={t('support.reason')} htmlFor="support-reason" required error={error}>
        <textarea
          rows={2}
          autoFocus
          placeholder={t('support.reasonPlaceholder')}
          className={inputClass(error)}
          {...fieldAria('support-reason', error)}
          {...register('reason', { onChange: () => clearErrors('reason') })}
        />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} busyLabel={t('support.entering')} submit={t('support.enterFull')} />
    </form>
  )
}
