/* Смена пароля сотрудника, вошедшего по логину и паролю (POST /me/profile/password). Совпадение повтора проверяется на
   клиенте для удобства; правила пароля, неверный текущий пароль и блокировку после неудач проверяет сервер — ошибки под полями. */
import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { PasswordInput } from '@/global/components/PasswordInput'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { FormAlert } from '@/pages/auth/components/FormAlert'
import { useChangeOwnPasswordMutation } from '../api/profileApi'

type Form = { currentPassword: string; newPassword: string; repeat: string }

export function PasswordDialog({ onClose }: { onClose: () => void }) {
  const { t } = useTranslation()
  const [change, { isLoading }] = useChangeOwnPasswordMutation()
  const [error, setError] = useState('')
  const { register, handleSubmit, setError: setFieldError, clearErrors, formState } = useForm<Form>({ defaultValues: { currentPassword: '', newPassword: '', repeat: '' } })
  const e = formState.errors

  const onSubmit = handleSubmit(async v => {
    setError('')
    if (!v.currentPassword) return setFieldError('currentPassword', { message: t('profile.password.required') }, { shouldFocus: true })
    if (v.newPassword !== v.repeat) return setFieldError('repeat', { message: t('auth.change.mismatch') }, { shouldFocus: true })
    try {
      await change({ currentPassword: v.currentPassword, newPassword: v.newPassword }).unwrap()
      toast.success(t('profile.password.done'))
      onClose()
    } catch (err) {
      // 401 — неверный текущий пароль (текст сервера про логин здесь не к месту); блокировка (LOCKED) и прочее — текстом сервера
      if (isApiError(err) && err.status === 401) setFieldError('currentPassword', { message: t('profile.password.wrong') }, { shouldFocus: true })
      else if (!applyServerErrors(err, setFieldError, ['currentPassword', 'newPassword'])) setError(errorMessage(err, t('common.saveError')))
    }
  })

  const field = (name: keyof Form, id: string, label: string, auto: string) => (
    <Field label={label} htmlFor={id} required error={e[name]?.message}>
      <PasswordInput autoComplete={auto} className={inputClass(e[name])} {...fieldAria(id, e[name]?.message, true)} {...register(name, { onChange: () => clearErrors(name) })} />
    </Field>
  )

  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={t('profile.password.title')} text={t('profile.password.text')}>
      <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
        {error && <FormAlert>{error}</FormAlert>}
        {field('currentPassword', 'pw-current', t('profile.password.current'), 'current-password')}
        {field('newPassword', 'pw-new', t('auth.change.newPassword'), 'new-password')}
        {field('repeat', 'pw-repeat', t('auth.change.repeat'), 'new-password')}
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('profile.password.submit')} busyLabel={t('profile.password.saving')} />
      </form>
    </FormDialog>
  )
}
