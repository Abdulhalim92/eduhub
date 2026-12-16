/* «Отклонить заявку»: причина обязательна (проверяет сервер), попадает в заявку и журнал аудита. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useDeclineConnectRequestMutation } from '../api/requestsApi'
import type { ConnectRequest } from '../api/types'

export function DeclineDialog({ request, onClose }: { request: ConnectRequest | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [decline, { isLoading }] = useDeclineConnectRequestMutation()
  return (
    <FormDialog
      open={!!request}
      busy={isLoading}
      onClose={onClose}
      title={t('requests.declineTitle', { number: request?.number ?? '' })}
      text={request ? `${request.centerName} · ${request.ownerName}` : undefined}
    >
      {request && <DeclineForm key={request.id} request={request} busy={isLoading} decline={decline} onClose={onClose} />}
    </FormDialog>
  )
}

type FormProps = { request: ConnectRequest; busy: boolean; decline: ReturnType<typeof useDeclineConnectRequestMutation>[0]; onClose: () => void }

function DeclineForm({ request: r, busy, decline, onClose }: FormProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => decline({ id: r.id, reason: v.reason.trim() }).unwrap(),
      err => applyServerErrors(err, setError, ['reason']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('requests.declined', { number: r.number }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('requests.reason')} htmlFor="rd-reason" required error={e.reason?.message}>
        <textarea
          rows={3}
          placeholder={t('requests.reasonPlaceholder')}
          className={inputClass(e.reason)}
          {...fieldAria('rd-reason', e.reason?.message)}
          {...register('reason', { onChange: () => clearErrors('reason') })}
        />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('requests.declineSubmit')} busyLabel={t('requests.declining')} danger />
    </form>
  )
}
