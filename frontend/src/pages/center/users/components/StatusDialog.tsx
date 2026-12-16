/* Блокировка ученика или возврат доступа: причина обязательна (не короче 5 символов — проверяет сервер), запись в журнал аудита. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useSetStudentStatusMutation } from '../api/usersApi'
import type { UserStatus } from '../api/types'

export type StatusTarget = { centerId: number; id: number; name: string; status: UserStatus }

export function StatusDialog({ target, onClose }: { target: StatusTarget | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [setStatus, { isLoading }] = useSetStudentStatusMutation()
  const block = target?.status === 'blocked'
  return (
    <FormDialog open={!!target} busy={isLoading} onClose={onClose} title={block ? t('users.block.title') : t('users.unblock.title')} text={target?.name}>
      {target && <StatusForm key={`${target.id}${target.status}`} target={target} busy={isLoading} setStatus={setStatus} onClose={onClose} />}
    </FormDialog>
  )
}

function StatusForm({ target, busy, setStatus, onClose }: { target: StatusTarget; busy: boolean; setStatus: ReturnType<typeof useSetStudentStatusMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const block = target.status === 'blocked'
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const error = formState.errors.reason?.message
  const onSubmit = handleSubmit(async v => {
    const ok = await submitForm(
      () => setStatus({ centerId: target.centerId, id: target.id, status: target.status, reason: v.reason.trim() }).unwrap(),
      err => applyServerErrors(err, setError, ['reason']),
      t('common.saveError'),
    )
    if (ok === undefined) return
    toast.success(block ? t('users.block.done', { name: target.name }) : t('users.unblock.done', { name: target.name }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-amber-200 bg-amber-50 p-3 text-[11px] leading-relaxed text-amber-900">{block ? t('users.block.note') : t('users.unblock.note')}</p>
      <Field label={t('users.reason')} htmlFor="usr-reason" required error={error}>
        <textarea
          rows={2}
          autoFocus
          placeholder={block ? t('users.block.placeholder') : t('users.unblock.placeholder')}
          className={inputClass(error)}
          {...fieldAria('usr-reason', error)}
          {...register('reason', { onChange: () => clearErrors('reason') })}
        />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} danger={block} submit={block ? t('users.block.submit') : t('users.unblock.submit')} />
    </form>
  )
}
