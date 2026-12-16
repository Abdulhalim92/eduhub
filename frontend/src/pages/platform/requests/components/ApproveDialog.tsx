/* «Одобрить заявку» (PLT-CTR-070 → PLT-CTR-020): название центра (можно уточнить) и логин администратора. Сервер создаёт центр на тарифе
   «Старт» и администратора с временным паролем; пароль показывается один раз, окно закрывается только кнопкой «Готово» (BR-025). */
import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { CredentialsView } from '@/features/access/CredentialsView'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useApproveConnectRequestMutation } from '../api/requestsApi'
import type { ApproveInput, ApproveResult, ConnectRequest } from '../api/types'
import { formatPhone } from '@/lib/format'

export function ApproveDialog({ request, onClose }: { request: ConnectRequest | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [approve, { isLoading }] = useApproveConnectRequestMutation()
  const [done, setDone] = useState<ApproveResult | null>(null)
  const close = () => {
    setDone(null)
    onClose()
  }
  return (
    <FormDialog
      open={!!request}
      busy={isLoading}
      locked={!!done}
      onClose={close}
      title={done ? t('access.issuedTitle') : t('requests.approveTitle', { number: request?.number ?? '' })}
      text={done ? `${done.center.owner} · ${done.center.name}` : t('requests.approveText')}
    >
      {done ? (
        <CredentialsView creds={done} onDone={close} />
      ) : (
        request && <ApproveForm key={request.id} request={request} busy={isLoading} approve={approve} onDone={setDone} onCancel={close} />
      )}
    </FormDialog>
  )
}

type FormProps = {
  request: ConnectRequest
  busy: boolean
  approve: ReturnType<typeof useApproveConnectRequestMutation>[0]
  onDone: (r: ApproveResult) => void
  onCancel: () => void
}

function ApproveForm({ request: r, busy, approve, onDone, onCancel }: FormProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm<ApproveInput>({ defaultValues: { name: r.centerName, adminLogin: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => approve({ id: r.id, name: v.name.trim(), adminLogin: v.adminLogin.trim() }).unwrap(),
      err => {
        // ошибку логина сервер отдаёт под ключом login — показываем под полем «Логин администратора»
        const login = (err as { fields?: Record<string, string> }).fields?.login
        if (login) setError('adminLogin', { message: login })
        return applyServerErrors(err, setError, ['name', 'adminLogin']) || !!login
      },
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('requests.approved', { name: res.center.name }))
    onDone(res)
  })
  const reg = (k: keyof ApproveInput, hint = false) => ({ className: inputClass(e[k]), ...fieldAria(`ra-${k}`, e[k]?.message, hint), ...register(k, { onChange: () => clearErrors(k) }) })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <dl className="grid grid-cols-[7rem_1fr] gap-x-3 gap-y-1.5 rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px]">
        <dt className="text-slate-500">{t('requests.columns.owner')}</dt>
        <dd className="text-heading">
          {r.ownerName} · {formatPhone(r.phone)}
        </dd>
        <dt className="text-slate-500">{t('requests.city')}</dt>
        <dd className="text-heading">{[r.city, r.direction].filter(Boolean).join(' · ')}</dd>
      </dl>
      <Field label={t('requests.name')} htmlFor="ra-name" required error={e.name?.message}>
        <input {...reg('name')} />
      </Field>
      <Field label={t('centerNew.fields.adminLogin')} htmlFor="ra-adminLogin" required hint={t('centerNew.fields.adminLoginHint')} error={e.adminLogin?.message}>
        <input autoComplete="off" {...reg('adminLogin', true)} />
      </Field>
      <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">{t('centerNew.note')}</p>
      <FormFooter busy={busy} onCancel={onCancel} submit={t('requests.approveSubmit')} busyLabel={t('centerNew.connecting')} />
    </form>
  )
}
