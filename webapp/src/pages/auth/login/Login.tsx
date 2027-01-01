/* Вход: по телефону и SMS-коду (SYS-ACC-030, основной) или по логину и паролю (SYS-ACC-010, запасной; временный пароль — обязательная смена).
   Сотрудник центра (преподаватель) отмечает «Я сотрудник центра»: логин сотрудника проверяет /auth/staff/login, а не вход кабинетов.
   После входа — раздел своей роли (ученик, родитель, преподаватель); владелец и администратор центра — на страницу со ссылкой в кабинет центра.
   Проверки (одинаковое сообщение, блокировка после 5 попыток, срок и лимиты кода) — на сервере. */
import { useEffect, useState } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { useDispatch } from 'react-redux'
import { useNavigate, useSearchParams } from 'react-router'
import { baseApi } from '@/api/baseApi'
import { errorMessage } from '@/api/errors'
import { homeFor } from '@/app/navigation'
import type { AppDispatch } from '@/app/store'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { fieldAria } from '@/global/components/form-styles'
import { LanguageSwitch } from '@/global/components/LanguageSwitch'
import { PasswordInput } from '@/global/components/PasswordInput'
import { applyServerErrors } from '@/lib/server-errors'
import { saveSession } from '@/lib/session'
import { cn } from '@/lib/utils'
import {
  useChangePasswordMutation,
  useLoginMutation,
  useStaffChangePasswordMutation,
  useStaffLoginMutation,
  type PasswordSignedIn,
} from '@/pages/auth/api/authApi'
import type { SignedIn } from '@/pages/auth/api/types'
import { authInput } from '@/pages/auth/components/auth-styles'
import { AuthLayout } from '@/pages/auth/components/AuthLayout'
import { FormAlert } from '@/pages/auth/components/FormAlert'
import { SmsLoginForm } from './components/SmsLoginForm'

type Method = 'sms' | 'password'
type Creds = { login: string; password: string; staff: boolean }

/** Возврат после входа — только на свой путь (не на чужой сайт по ссылке ?next=https://…). */
const safeNext = (next: string | null) => (next && next.startsWith('/') && !next.startsWith('//') ? next : null)

export function Login() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const [params] = useSearchParams()
  const [method, setMethod] = useState<Method>('sms')
  const [creds, setCreds] = useState<Creds | null>(null)
  const dispatch = useDispatch<AppDispatch>()
  // после выхода или истёкшей сессии данные прежнего пользователя не должны остаться в кеше
  useEffect(() => {
    dispatch(baseApi.util.resetApiState())
  }, [dispatch])

  const enter = ({ session, token, refreshToken }: SignedIn) => {
    saveSession(session, token, refreshToken)
    navigate(safeNext(params.get('next')) ?? homeFor(session.role), { replace: true })
  }

  if (creds)
    return (
      <AuthLayout title={t('auth.change.title')} subtitle={t('auth.change.text')}>
        <ChangeForm creds={creds} onDone={enter} />
      </AuthLayout>
    )

  return (
    <AuthLayout title={t('auth.title')} subtitle={t('auth.subtitle')} footer={<LanguageSwitch />}>
      <div role="tablist" aria-label={t('auth.method.label')} className="mb-5 grid grid-cols-2 gap-1 rounded-xl bg-slate-100 p-1">
        {(['sms', 'password'] as const).map(m => (
          <button
            key={m}
            type="button"
            role="tab"
            id={`login-tab-${m}`}
            aria-selected={method === m}
            aria-controls={`login-panel-${m}`}
            onClick={() => setMethod(m)}
            className={cn('min-h-9 rounded-lg px-2 text-xs font-semibold transition', method === m ? 'bg-white text-heading shadow-xs' : 'text-slate-500 hover:text-slate-700')}
          >
            {t(`auth.method.${m}`)}
          </button>
        ))}
      </div>
      <div role="tabpanel" id={`login-panel-${method}`} aria-labelledby={`login-tab-${method}`}>
        {method === 'sms' ? (
          <SmsLoginForm onSignedIn={enter} />
        ) : (
          <LoginForm
            onSuccess={(r, c) => {
              if (r.mustChange) setCreds(c)
              else enter(r)
            }}
          />
        )}
      </div>
    </AuthLayout>
  )
}

function LoginForm({ onSuccess }: { onSuccess: (r: PasswordSignedIn, creds: Creds) => void }) {
  const { t } = useTranslation()
  const [signIn, plain] = useLoginMutation()
  const [staffSignIn, staff] = useStaffLoginMutation()
  const isLoading = plain.isLoading || staff.isLoading
  const [error, setError] = useState('')
  const { register, handleSubmit, setValue } = useForm({ defaultValues: { login: '', password: '', staff: false } })

  const onSubmit = handleSubmit(async v => {
    setError('')
    try {
      const creds = { login: v.login, password: v.password }
      onSuccess(await (v.staff ? staffSignIn(creds) : signIn(creds)).unwrap(), v)
    } catch (e) {
      // одно сообщение для «нет логина» и «не тот пароль»; пароль стираем, логин оставляем
      setError(errorMessage(e, t('common.loadError')))
      setValue('password', '')
    }
  })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      {error && <FormAlert>{error}</FormAlert>}
      <Field label={t('auth.login.login')} htmlFor="login-login">
        <input id="login-login" autoComplete="username" autoCapitalize="none" spellCheck={false} autoFocus className={authInput()} {...register('login')} />
      </Field>
      <Field label={t('auth.login.password')} htmlFor="login-password">
        <PasswordInput id="login-password" autoComplete="current-password" className={authInput()} {...register('password')} />
      </Field>
      <label htmlFor="login-staff" className="flex min-h-11 cursor-pointer items-center gap-3 rounded-xl border border-slate-200 px-3 text-sm text-slate-700">
        <input id="login-staff" type="checkbox" className="size-4 accent-brand" {...register('staff')} />
        <span>
          <span className="block font-semibold text-heading">{t('auth.login.staff')}</span>
          <span className="block text-[11px] text-slate-500">{t('auth.login.staffHint')}</span>
        </span>
      </label>
      <Button type="submit" size="lg" className="w-full" disabled={isLoading}>
        {isLoading ? t('auth.login.submitting') : t('auth.login.submit')}
      </Button>
      <p className="text-[11px] text-slate-500">{t('auth.login.hint')}</p>
    </form>
  )
}

function ChangeForm({ creds, onDone }: { creds: Creds; onDone: (r: SignedIn) => void }) {
  const { t } = useTranslation()
  const [changePassword, plain] = useChangePasswordMutation()
  const [staffChangePassword, staff] = useStaffChangePasswordMutation()
  const isLoading = plain.isLoading || staff.isLoading
  const [error, setError] = useState('')
  const { register, handleSubmit, setError: setFieldError, clearErrors, formState } = useForm({ defaultValues: { newPassword: '', repeat: '' } })
  const errors = formState.errors

  const onSubmit = handleSubmit(async v => {
    setError('')
    // совпадение повтора — проверка удобства на клиенте; правила пароля проверяет сервер
    if (v.newPassword !== v.repeat) {
      setFieldError('repeat', { message: t('auth.change.mismatch') }, { shouldFocus: true })
      return
    }
    try {
      const body = { login: creds.login, password: creds.password, newPassword: v.newPassword }
      onDone(await (creds.staff ? staffChangePassword(body) : changePassword(body)).unwrap())
    } catch (e) {
      if (!applyServerErrors(e, setFieldError, ['newPassword'])) setError(errorMessage(e, t('common.saveError')))
    }
  })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      {error && <FormAlert>{error}</FormAlert>}
      <Field label={t('auth.change.newPassword')} htmlFor="change-new" error={errors.newPassword?.message}>
        <PasswordInput
          autoComplete="new-password"
          autoFocus
          className={authInput(errors.newPassword)}
          {...fieldAria('change-new', errors.newPassword?.message)}
          {...register('newPassword', { onChange: () => clearErrors('newPassword') })}
        />
      </Field>
      <Field label={t('auth.change.repeat')} htmlFor="change-repeat" error={errors.repeat?.message}>
        <PasswordInput
          autoComplete="new-password"
          className={authInput(errors.repeat)}
          {...fieldAria('change-repeat', errors.repeat?.message)}
          {...register('repeat', { onChange: () => clearErrors('repeat') })}
        />
      </Field>
      <Button type="submit" size="lg" className="w-full" disabled={isLoading}>
        {isLoading ? t('auth.login.submitting') : t('auth.change.submit')}
      </Button>
    </form>
  )
}
