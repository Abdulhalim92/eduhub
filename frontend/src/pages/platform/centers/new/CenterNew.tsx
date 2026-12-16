/* «Подключить центр» (PLT-CTR-020): название, город, владелец, телефон, логин администратора. Центр подключается на тарифе «Старт»;
   после подключения — логин и временный пароль администратора один раз, затем переход в реестр. */
import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Button } from '@/components/ui/button'
import { CredentialsView } from '@/features/access/CredentialsView'
import { useGetDictionariesQuery } from '@/features/dictionaries/api/dictionariesApi'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useConnectCenterMutation, type ConnectCenterInput, type ConnectCenterResult } from './api/centerNewApi'
import { FormSelect } from '@/global/components/Select'

export function CenterNew() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const cities = useGetDictionariesQuery().data?.cities ?? []
  const [connect, { isLoading }] = useConnectCenterMutation()
  const [done, setDone] = useState<ConnectCenterResult | null>(null)
  const { control, register, handleSubmit, setError, clearErrors, formState } = useForm<ConnectCenterInput>({ defaultValues: { name: '', city: '', owner: '', phone: '', adminLogin: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const body = { name: v.name.trim(), city: v.city, owner: v.owner.trim(), phone: v.phone.trim(), adminLogin: v.adminLogin.trim() }
    const res = await submitForm(
      () => connect(body).unwrap(),
      err => {
        // ошибку логина сервер отдаёт под ключом login — показываем под полем «Логин администратора»
        const login = (err as { fields?: Record<string, string> }).fields?.login
        if (login) setError('adminLogin', { message: login })
        return applyServerErrors(err, setError, ['name', 'city', 'owner', 'phone', 'adminLogin']) || !!login
      },
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('centerNew.done', { name: res.center.name }))
    setDone(res)
  })
  const reg = (k: keyof ConnectCenterInput, hint = false) => ({ className: inputClass(e[k]), ...fieldAria(`cn-${k}`, e[k]?.message, hint), ...register(k, { onChange: () => clearErrors(k) }) })
  const sel = (k: Parameters<typeof reg>[0]) => ({ control, name: k, onValueChange: () => clearErrors(k), ...fieldAria(`cn-${k}`, e[k]?.message) })

  return (
    <Page title={t('centerNew.title')} subtitle={t('centerNew.subtitle')}>
      <Panel className="max-w-2xl p-5 sm:p-6">
        <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
          <Field label={t('centerNew.fields.name')} htmlFor="cn-name" required error={e.name?.message}>
            <input placeholder={t('centerNew.fields.namePlaceholder')} {...reg('name')} />
          </Field>
          <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
            <Field label={t('centerNew.fields.city')} htmlFor="cn-city" required error={e.city?.message}>
              <FormSelect {...sel('city')}>
                <option value="">{t('centerNew.fields.chooseCity')}</option>
                {cities.map(c => (
                  <option key={c} value={c}>
                    {c}
                  </option>
                ))}
              </FormSelect>
            </Field>
            <Field label={t('centerNew.fields.phone')} htmlFor="cn-phone" required error={e.phone?.message}>
              <input type="tel" placeholder="+992 90 000 00 00" {...reg('phone')} />
            </Field>
          </div>
          <Field label={t('centerNew.fields.owner')} htmlFor="cn-owner" required error={e.owner?.message}>
            <input placeholder={t('centerNew.fields.ownerPlaceholder')} {...reg('owner')} />
          </Field>
          <Field label={t('centerNew.fields.adminLogin')} htmlFor="cn-adminLogin" required hint={t('centerNew.fields.adminLoginHint')} error={e.adminLogin?.message}>
            <input autoComplete="off" {...reg('adminLogin', true)} />
          </Field>
          <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">{t('centerNew.note')}</p>
          <div className="flex justify-end gap-2">
            <Button type="button" variant="outline" size="lg" onClick={() => navigate('/platform/centers')} disabled={isLoading}>
              {t('common.cancel')}
            </Button>
            <Button type="submit" size="lg" disabled={isLoading}>
              {isLoading ? t('centerNew.connecting') : t('centerNew.submit')}
            </Button>
          </div>
        </form>
      </Panel>
      <FormDialog open={!!done} busy={false} locked onClose={() => navigate('/platform/centers')} title={t('access.issuedTitle')} text={done ? `${done.center.owner} · ${done.center.name}` : undefined}>
        {done && <CredentialsView creds={done} onDone={() => navigate(`/platform/centers?q=${encodeURIComponent(done.center.name)}`)} />}
      </FormDialog>
    </Page>
  )
}
