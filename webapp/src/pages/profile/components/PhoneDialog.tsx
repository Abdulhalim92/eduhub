/* Смена номера (SYS-ACC-050, сценарий 27): новый номер → код на этот номер → подтверждение. Пока код не введён, вход идёт
   по старому номеру. Номер другого аккаунта и повтор раньше минуты сервер отклоняет с сообщением. Неверный код — ошибка
   под полем кода, сессия сохраняется. */
import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { formatPhone } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { useConfirmPhoneMutation, useRequestPhoneMutation } from '../api/profileApi'
import type { MyProfile } from '../api/types'

export function PhoneDialog({ onClose, onChanged }: { onClose: () => void; onChanged: (p: MyProfile) => void }) {
  const { t } = useTranslation()
  const [sentTo, setSentTo] = useState('')
  const [request, r] = useRequestPhoneMutation()
  const [confirm, c] = useConfirmPhoneMutation()
  const busy = r.isLoading || c.isLoading
  return (
    <FormDialog open busy={busy} onClose={onClose} title={t('profile.phoneChange.title')} text={sentTo ? t('auth.sms.sentTo', { phone: formatPhone(sentTo) }) : t('profile.phoneChange.text')}>
      {sentTo ? (
        <CodeStep phone={sentTo} busy={busy} confirm={code => confirm(code).unwrap()} onBack={() => setSentTo('')} onClose={onClose} onChanged={onChanged} />
      ) : (
        <PhoneStep busy={busy} request={phone => request(phone).unwrap()} onSent={setSentTo} onClose={onClose} />
      )}
    </FormDialog>
  )
}

type PhoneStepProps = { busy: boolean; request: (phone: string) => Promise<unknown>; onSent: (phone: string) => void; onClose: () => void }

function PhoneStep({ busy, request, onSent, onClose }: PhoneStepProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, formState } = useForm({ defaultValues: { newPhone: '' } })
  const err = formState.errors.newPhone?.message

  const onSubmit = handleSubmit(async f => {
    const phone = f.newPhone.trim()
    if (!phone) return setError('newPhone', { message: t('profile.phoneChange.required') }, { shouldFocus: true })
    try {
      await request(phone)
      onSent(phone)
    } catch (e) {
      // номер занят, повтор раньше минуты — тоже про номер: под полем
      if (!applyServerErrors(e, setError, ['newPhone'])) setError('newPhone', { message: errorMessage(e, t('common.saveError')) }, { shouldFocus: true })
    }
  })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('profile.phoneChange.newPhone')} htmlFor="ph-new" required hint={t('auth.sms.phoneHint')} error={err}>
        <input
          {...register('newPhone')}
          {...fieldAria('ph-new', err, true)}
          type="tel"
          inputMode="tel"
          autoComplete="tel"
          placeholder={t('auth.sms.phonePlaceholder')}
          className={inputClass(err)}
        />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('auth.sms.send')} busyLabel={t('auth.sms.sending')} />
    </form>
  )
}

type CodeStepProps = {
  phone: string
  busy: boolean
  confirm: (code: string) => Promise<MyProfile>
  onBack: () => void
  onClose: () => void
  onChanged: (p: MyProfile) => void
}

function CodeStep({ phone, busy, confirm, onBack, onClose, onChanged }: CodeStepProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, formState } = useForm({ defaultValues: { code: '' } })
  const err = formState.errors.code?.message

  const onSubmit = handleSubmit(async f => {
    const code = f.code.trim()
    if (!/^\d{4,8}$/.test(code)) return setError('code', { message: t('profile.phoneChange.codeError') }, { shouldFocus: true })
    try {
      const p = await confirm(code)
      toast.success(t('profile.phoneChange.done', { phone: formatPhone(phone) }))
      onChanged(p)
    } catch (e) {
      if (isApiError(e) && (e.code === 'UNAUTHORIZED' || e.code === 'LOCKED')) return setError('code', { message: e.message }, { shouldFocus: true })
      toast.error(errorMessage(e, t('common.saveError')))
    }
  })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('auth.sms.code')} htmlFor="ph-code" required error={err}>
        <input {...register('code')} {...fieldAria('ph-code', err)} inputMode="numeric" autoComplete="one-time-code" maxLength={8} className={inputClass(err)} />
      </Field>
      <button type="button" onClick={onBack} disabled={busy} className="self-start text-xs font-semibold text-brand hover:underline">
        {t('auth.sms.changePhone')}
      </button>
      <FormFooter busy={busy} onCancel={onClose} submit={t('profile.phoneChange.confirm')} busyLabel={t('auth.sms.submitting')} />
    </form>
  )
}
