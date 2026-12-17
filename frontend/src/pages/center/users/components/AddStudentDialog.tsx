/* «Добавить ученика»: ФИО, телефон, логин, группа (необязательно). Проверки — на сервере (дубль телефона, занятый логин, мест нет);
   после добавления — логин и временный пароль один раз (CTR-USR-010, критерий 6). */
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
import { useAddStudentMutation } from '../api/usersApi'
import type { AddStudentResult } from '../api/types'
import { FormSelect } from '@/global/components/Select'

type Props = { open: boolean; centerId: number; groups: { id: number; name: string }[]; onClose: () => void }

export function AddStudentDialog({ open, centerId, groups, onClose }: Props) {
  const { t } = useTranslation()
  const [add, { isLoading }] = useAddStudentMutation()
  const [added, setAdded] = useState<AddStudentResult | null>(null)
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
      title={added ? t('userAccess.issuedTitle') : t('users.addTitle')}
      text={added ? added.student.name : t('users.addText')}
    >
      {added ? (
        <CredentialsView creds={added.credentials} onDone={close} />
      ) : (
        open && <AddForm centerId={centerId} groups={groups} busy={isLoading} add={add} onCancel={close} onAdded={setAdded} />
      )}
    </FormDialog>
  )
}

type Values = { name: string; phone: string; login: string; groupId: string }

function AddForm({
  centerId,
  groups,
  busy,
  add,
  onCancel,
  onAdded,
}: Omit<Props, 'open' | 'onClose'> & { busy: boolean; add: ReturnType<typeof useAddStudentMutation>[0]; onCancel: () => void; onAdded: (r: AddStudentResult) => void }) {
  const { t } = useTranslation()
  const { control, register, handleSubmit, setError, clearErrors, formState } = useForm<Values>({ defaultValues: { name: '', phone: '', login: '', groupId: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => add({ centerId, name: v.name.trim(), phone: v.phone.trim(), login: v.login.trim(), groupId: v.groupId ? Number(v.groupId) : null }).unwrap(),
      err => applyServerErrors(err, setError, ['name', 'phone', 'login', 'groupId']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('users.added', { name: res.student.name }))
    onAdded(res)
  })
  const text = (key: 'name' | 'phone' | 'login', label: string, placeholder: string, hint?: string) => (
    <Field label={label} htmlFor={`stu-${key}`} required hint={hint} error={e[key]?.message}>
      <input
        placeholder={placeholder}
        autoComplete="off"
        className={inputClass(e[key])}
        {...fieldAria(`stu-${key}`, e[key]?.message, !!hint)}
        {...register(key, { onChange: () => clearErrors(key) })}
      />
    </Field>
  )
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      {text('name', t('users.form.name'), t('users.form.namePlaceholder'))}
      {text('phone', t('users.form.phone'), '+992 90 000 00 00')}
      {text('login', t('userAccess.login'), 'amira.rahimova', t('userAccess.loginHint'))}
      <Field label={t('users.form.group')} htmlFor="stu-groupId" optional error={e.groupId?.message}>
        <FormSelect control={control} name="groupId" {...fieldAria('stu-groupId', e.groupId?.message)} onValueChange={() => clearErrors('groupId')}>
          <option value="">{t('users.form.noGroup')}</option>
          {groups.map(g => (
            <option key={g.id} value={g.id}>
              {g.name}
            </option>
          ))}
        </FormSelect>
      </Field>
      <FormFooter busy={busy} onCancel={onCancel} submit={t('users.form.submit')} />
    </form>
  )
}
