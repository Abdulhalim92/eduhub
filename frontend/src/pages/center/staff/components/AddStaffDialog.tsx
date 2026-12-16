/* «Добавить сотрудника»: ФИО, роль, телефон, логин. Проверки — на сервере (лимит тарифа, дубль телефона, занятый логин);
   после добавления — логин и временный пароль один раз (CTR-STF-010, критерии 7–8). */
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
import { useAddStaffMutation } from '../api/staffApi'
import type { AddStaffPayload, AddStaffResult } from '../api/types'
import { FormSelect } from '@/global/components/Select'

type Props = { open: boolean; centerId: number; roles: Record<string, string>; onClose: () => void }

export function AddStaffDialog({ open, centerId, roles, onClose }: Props) {
  const { t } = useTranslation()
  const [add, { isLoading }] = useAddStaffMutation()
  const [added, setAdded] = useState<AddStaffResult | null>(null)
  const close = () => {
    setAdded(null)
    onClose()
  }
  return (
    <FormDialog
      open={open}
      busy={isLoading}
      locked={!!added}
      onClose={close}
      title={added ? t('userAccess.issuedTitle') : t('staff.addTitle')}
      text={added ? added.staff.name : t('staff.addText')}
    >
      {added ? (
        <CredentialsView creds={added.credentials} onDone={close} />
      ) : (
        open && <AddForm centerId={centerId} roles={roles} busy={isLoading} add={add} onCancel={close} onAdded={setAdded} />
      )}
    </FormDialog>
  )
}

function AddForm({
  centerId,
  roles,
  busy,
  add,
  onCancel,
  onAdded,
}: Omit<Props, 'open' | 'onClose'> & { busy: boolean; add: ReturnType<typeof useAddStaffMutation>[0]; onCancel: () => void; onAdded: (r: AddStaffResult) => void }) {
  const { t } = useTranslation()
  const firstRole = 'teacher' in roles ? 'teacher' : (Object.keys(roles)[0] ?? '')
  const { control, register, handleSubmit, setError, clearErrors, formState } = useForm<AddStaffPayload>({ defaultValues: { name: '', role: firstRole, phone: '', login: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => add({ centerId, name: v.name.trim(), role: v.role, phone: v.phone.trim(), login: v.login.trim() }).unwrap(),
      err => applyServerErrors(err, setError, ['name', 'role', 'phone', 'login']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('staff.added', { name: res.staff.name }))
    onAdded(res)
  })
  const text = (key: 'name' | 'phone' | 'login', label: string, placeholder: string, hint?: string) => (
    <Field label={label} htmlFor={`stf-${key}`} required hint={hint} error={e[key]?.message}>
      <input
        placeholder={placeholder}
        autoComplete="off"
        className={inputClass(e[key])}
        {...fieldAria(`stf-${key}`, e[key]?.message, !!hint)}
        {...register(key, { onChange: () => clearErrors(key) })}
      />
    </Field>
  )
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      {text('name', t('users.form.name'), t('staff.namePlaceholder'))}
      <Field label={t('staff.role')} htmlFor="stf-role" required error={e.role?.message}>
        <FormSelect control={control} name="role" {...fieldAria('stf-role', e.role?.message)} onValueChange={() => clearErrors('role')}>
          {Object.entries(roles).map(([value, label]) => (
            <option key={value} value={value}>
              {label}
            </option>
          ))}
        </FormSelect>
      </Field>
      {text('phone', t('users.form.phone'), '+992 90 000 00 00')}
      {text('login', t('userAccess.login'), 'rustam.karimov', t('userAccess.loginHint'))}
      <FormFooter busy={busy} onCancel={onCancel} submit={t('users.form.submit')} />
    </form>
  )
}
