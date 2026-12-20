/* «Подключить центр» (PLT-CTR-020): одна страница из трёх разделов (центр, владелец, вход администратора),
   справа — как центр появится в реестре и что даёт бесплатный тариф. Центр подключается на тарифе «Старт»;
   после подключения на месте формы — «Готово» с логином и временным паролем администратора (показываются один раз).
   Правила полей проверяет сервер; клиент только подсказывает (свободно ли название, логин по названию). */
import { Building2, KeyRound, MapPin, RefreshCw, UserRound } from 'lucide-react'
import { useState } from 'react'
import { Controller, useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { useGetDictionariesQuery } from '@/features/dictionaries/api/dictionariesApi'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { cn } from '@/lib/utils'
import { useConnectCenterMutation, type ConnectCenterInput, type ConnectCenterResult } from './api/centerNewApi'
import { FreePlanCard, Preview } from './components/Aside'
import { Connected } from './components/Connected'
import { FormSection } from './components/FormSection'
import { NameStatus } from './components/NameStatus'
import { loginFromName } from './login-from-name'

/** В форме телефон хранится цифрами после +992 (до 9), на экране — группами «90 123 45 67». */
const PHONE_DIGITS = 9
const groupPhone = (d: string) => [d.slice(0, 2), d.slice(2, 5), d.slice(5, 7), d.slice(7, 9)].filter(Boolean).join(' ')

export function CenterNew() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const cities = useGetDictionariesQuery().data?.cities ?? []
  const [connect, { isLoading }] = useConnectCenterMutation()
  const [done, setDone] = useState<ConnectCenterResult | null>(null)
  const { control, register, handleSubmit, setError, clearErrors, setValue, formState } = useForm<ConnectCenterInput>({
    defaultValues: { name: '', city: '', owner: '', phone: '', adminLogin: '' },
  })
  const [name, city, owner] = useWatch({ control, name: ['name', 'city', 'owner'] })
  const e = formState.errors

  const onSubmit = handleSubmit(async v => {
    const digits = v.phone.replace(/\D/g, '')
    const body = { name: v.name.trim(), city: v.city, owner: v.owner.trim(), phone: digits ? `+992 ${groupPhone(digits)}` : '', adminLogin: v.adminLogin.trim() }
    const res = await submitForm(
      () => connect(body).unwrap(),
      err => {
        // занятое название сервер отдаёт как CONFLICT, ошибку логина — под ключом login: показываем под своими полями
        if (isApiError(err) && err.code === 'CONFLICT') {
          setError('name', { type: 'server', message: err.message }, { shouldFocus: true })
          return true
        }
        const login = isApiError(err) ? err.fields.login : undefined
        if (login) setError('adminLogin', { type: 'server', message: login })
        return applyServerErrors(err, setError, ['name', 'city', 'owner', 'phone', 'adminLogin']) || !!login
      },
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('centerNew.done', { name: res.center.name }))
    setDone(res)
  })

  const reg = (k: keyof ConnectCenterInput, hint = false) => ({
    className: inputClass(e[k]),
    ...fieldAria(`cn-${k}`, e[k]?.message, hint),
    ...register(k, { onChange: () => clearErrors(k) }),
  })

  if (done)
    return (
      <div className="py-2 sm:py-6">
        <Connected result={done} onOpen={() => navigate(`/platform/centers/${done.center.id}`)} />
      </div>
    )

  const suggestion = loginFromName(name)

  return (
    <Page title={t('centerNew.title')} subtitle={t('centerNew.subtitle')}>
      <div className="grid grid-cols-1 items-start gap-5 xl:grid-cols-[minmax(0,1fr)_22rem]">
        <Panel className="p-5 sm:p-7">
          <form onSubmit={onSubmit} noValidate className="flex flex-col gap-6">
            <FormSection icon={Building2} title={t('centerNew.sections.center')} hint={t('centerNew.sections.centerHint')}>
              <Field label={t('centerNew.fields.name')} htmlFor="cn-name" required error={e.name?.message}>
                <input placeholder={t('centerNew.fields.namePlaceholder')} {...reg('name')} />
                {!e.name && <NameStatus name={name} id="cn-name-status" />}
              </Field>
              <Field label={t('centerNew.fields.city')} required error={e.city?.message}>
                <Controller
                  control={control}
                  name="city"
                  render={({ field }) => (
                    <div role="radiogroup" aria-label={t('centerNew.fields.city')} aria-invalid={e.city ? true : undefined} className="flex flex-wrap gap-2">
                      {cities.map(c => {
                        const on = field.value === c
                        return (
                          <button
                            key={c}
                            type="button"
                            role="radio"
                            aria-checked={on}
                            onClick={() => {
                              field.onChange(c)
                              clearErrors('city')
                            }}
                            className={cn(
                              'inline-flex items-center gap-1.5 rounded-full border px-3.5 py-1.5 text-xs font-semibold transition',
                              on ? 'border-brand bg-brand text-white' : 'border-slate-200 bg-white text-slate-700 hover:border-brand/40 hover:bg-slate-50',
                            )}
                          >
                            {on && <MapPin className="size-3.5" aria-hidden />}
                            {c}
                          </button>
                        )
                      })}
                    </div>
                  )}
                />
              </Field>
            </FormSection>

            <FormSection icon={UserRound} title={t('centerNew.sections.owner')} hint={t('centerNew.sections.ownerHint')}>
              <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
                <Field label={t('centerNew.fields.owner')} htmlFor="cn-owner" required error={e.owner?.message}>
                  <input placeholder={t('centerNew.fields.ownerPlaceholder')} autoComplete="off" {...reg('owner')} />
                </Field>
                <Field label={t('centerNew.fields.phone')} htmlFor="cn-phone" required error={e.phone?.message}>
                  <Controller
                    control={control}
                    name="phone"
                    render={({ field }) => (
                      <div className={cn(inputClass(e.phone), 'flex items-center gap-2 focus-within:border-brand')}>
                        <span className="text-slate-400 select-none max-sm:text-base">+992</span>
                        <input
                          id="cn-phone"
                          type="tel"
                          inputMode="numeric"
                          autoComplete="off"
                          placeholder="90 123 45 67"
                          aria-invalid={e.phone ? true : undefined}
                          aria-describedby={e.phone ? 'cn-phone-error' : undefined}
                          value={groupPhone(field.value)}
                          onChange={ev => {
                            field.onChange(ev.target.value.replace(/\D/g, '').replace(/^992(?=\d{9})/, '').slice(0, PHONE_DIGITS))
                            clearErrors('phone')
                          }}
                          onBlur={field.onBlur}
                          ref={field.ref}
                          className="min-w-0 flex-1 bg-transparent outline-none"
                        />
                      </div>
                    )}
                  />
                </Field>
              </div>
            </FormSection>

            <FormSection icon={KeyRound} title={t('centerNew.sections.admin')} hint={t('centerNew.sections.adminHint')}>
              <Field label={t('centerNew.fields.adminLogin')} htmlFor="cn-adminLogin" required hint={t('centerNew.fields.adminLoginHint')} error={e.adminLogin?.message}>
                <div className="relative">
                  <input autoComplete="off" spellCheck={false} placeholder={suggestion || 'ilm.admin'} {...reg('adminLogin', true)} className={cn(inputClass(e.adminLogin), 'pr-32')} />
                  {suggestion && (
                    <button
                      type="button"
                      title={t('centerNew.fields.fromNameHint')}
                      onClick={() => {
                        setValue('adminLogin', suggestion, { shouldDirty: true })
                        clearErrors('adminLogin')
                      }}
                      className="absolute top-1/2 right-2 inline-flex -translate-y-1/2 items-center gap-1.5 rounded-lg px-2 py-1 text-[11px] font-semibold text-brand hover:bg-brand-subtle"
                    >
                      <RefreshCw className="size-3.5" aria-hidden />
                      {t('centerNew.fields.fromName')}
                    </button>
                  )}
                </div>
              </Field>
            </FormSection>

            <div className="flex flex-col-reverse gap-2 border-t border-slate-100 pt-6 sm:flex-row sm:justify-end">
              <Button type="button" variant="outline" size="lg" onClick={() => navigate('/platform/centers')} disabled={isLoading}>
                {t('common.cancel')}
              </Button>
              <Button type="submit" size="lg" disabled={isLoading}>
                {isLoading ? t('centerNew.connecting') : t('centerNew.submit')}
              </Button>
            </div>
          </form>
        </Panel>
        <aside className="flex flex-col gap-4 xl:sticky xl:top-6">
          <Preview name={name} city={city} owner={owner} />
          <FreePlanCard />
        </aside>
      </div>
    </Page>
  )
}
