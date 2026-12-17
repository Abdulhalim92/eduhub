/* Заблокировать или разблокировать центр: причина обязательна (не короче 5 символов — проверяет сервер),
   последствия показаны до подтверждения (BR-012). */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useSetCenterStatusMutation } from './api/centerStatusApi'
import type { CenterDto } from './api/types'

export function CenterStatusDialog({ center, onClose }: { center: CenterDto | null; onClose: () => void }) {
  const { t } = useTranslation()
  const [setStatus, { isLoading }] = useSetCenterStatusMutation()
  const block = center?.status === 'active'
  return (
    <FormDialog open={!!center} busy={isLoading} onClose={onClose} title={block ? t('centerStatus.blockTitle') : t('centerStatus.unblockTitle')} text={center?.name}>
      {center && <StatusForm key={center.id} center={center} busy={isLoading} setStatus={setStatus} onClose={onClose} />}
    </FormDialog>
  )
}

function StatusForm({ center, busy, setStatus, onClose }: { center: CenterDto; busy: boolean; setStatus: ReturnType<typeof useSetCenterStatusMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const block = center.status === 'active'
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const error = formState.errors.reason?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => setStatus({ centerId: center.id, status: block ? 'blocked' : 'active', reason: v.reason.trim() }).unwrap(),
      e => applyServerErrors(e, setError, ['reason']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(block ? t('centerStatus.blocked', { name: center.name }) : t('centerStatus.unblocked', { name: center.name }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-amber-200 bg-amber-50 p-3 text-[11px] leading-relaxed text-amber-900">{block ? t('centerStatus.blockNote') : t('centerStatus.unblockNote')}</p>
      <Field label={t('centerStatus.reason')} htmlFor="center-status-reason" required error={error}>
        <textarea
          rows={2}
          autoFocus
          placeholder={block ? t('centerStatus.blockPlaceholder') : t('centerStatus.unblockPlaceholder')}
          className={inputClass(error)}
          {...fieldAria('center-status-reason', error)}
          {...register('reason', { onChange: () => clearErrors('reason') })}
        />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} danger={block} submit={block ? t('centerStatus.block') : t('centerStatus.unblock')} />
    </form>
  )
}
