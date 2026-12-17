/* Выдача или сброс данных для входа сотруднику или ученику (BR-025): основание обязательно; при первой выдаче администратор
   придумывает логин. Новый временный пароль показывается один раз, прежний перестаёт работать. */
import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useResetUserAccessMutation } from './api/accessApi'
import type { IssuedCredentials, UserAccessTarget } from './api/types'
import { CredentialsView } from './CredentialsView'

export function UserAccessDialog({ target, onClose }: { target: UserAccessTarget | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [reset, { isLoading }] = useResetUserAccessMutation()
  const [issued, setIssued] = useState<IssuedCredentials | null>(null)
  const close = () => {
    setIssued(null)
    onClose()
  }
  const title = issued ? t('userAccess.issuedTitle') : target?.hasAccess ? t('userAccess.resetTitle') : t('userAccess.issueTitle')
  return (
    <FormDialog open={!!target} busy={isLoading} locked={!!issued} onClose={close} title={title} text={target?.name}>
      {issued ? (
        <CredentialsView creds={issued} onDone={close} />
      ) : (
        target && <AccessForm key={`${target.kind}${target.id}`} target={target} busy={isLoading} onCancel={close} onIssued={setIssued} reset={reset} />
      )}
    </FormDialog>
  )
}

type FormProps = {
  target: UserAccessTarget
  busy: boolean
  onCancel: () => void
  onIssued: (c: IssuedCredentials) => void
  reset: ReturnType<typeof useResetUserAccessMutation>[0]
}

function AccessForm({ target, busy, onCancel, onIssued, reset }: FormProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { login: '', reason: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => reset({ ...target, login: target.hasAccess ? '' : v.login.trim(), reason: v.reason.trim() }).unwrap(),
      err => applyServerErrors(err, setError, ['login', 'reason']),
      t('common.saveError'),
    )
    if (res) onIssued(res)
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-amber-200 bg-amber-50 p-3 text-[11px] leading-relaxed text-amber-900">
        {target.hasAccess ? t('userAccess.resetNote') : t('userAccess.issueNote')}
      </p>
      {!target.hasAccess && (
        <Field label={t('userAccess.login')} htmlFor="ua-login" required hint={t('userAccess.loginHint')} error={e.login?.message}>
          <input autoComplete="off" className={inputClass(e.login)} {...fieldAria('ua-login', e.login?.message, true)} {...register('login', { onChange: () => clearErrors('login') })} />
        </Field>
      )}
      <Field label={t('userAccess.reason')} htmlFor="ua-reason" required error={e.reason?.message}>
        <textarea rows={2} className={inputClass(e.reason)} {...fieldAria('ua-reason', e.reason?.message)} {...register('reason', { onChange: () => clearErrors('reason') })} />
      </Field>
      <FormFooter busy={busy} onCancel={onCancel} submit={target.hasAccess ? t('userAccess.resetSubmit') : t('userAccess.issueSubmit')} />
    </form>
  )
}
