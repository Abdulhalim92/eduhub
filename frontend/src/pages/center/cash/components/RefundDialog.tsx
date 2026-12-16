/* Возврат денег по платежу (CTR-FIN-090): причина обязательна; запись в журнал, крупное сторно — сигнал владельцу. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { formatMoney } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useRefundPaymentMutation } from '../api/cashApi'
import type { Payment } from '../api/types'

export function RefundDialog({ payment, centerId, onClose }: { payment: Payment | null; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [refund, { isLoading }] = useRefundPaymentMutation()
  return (
    <FormDialog open={!!payment} busy={isLoading} onClose={onClose} title={t('cash.refund.title')} text={payment ? t('cash.refund.text', { receipt: payment.receiptNo, amount: formatMoney(payment.final) }) : undefined}>
      {payment && <RefundForm key={payment.id} payment={payment} centerId={centerId} busy={isLoading} refund={refund} onClose={onClose} />}
    </FormDialog>
  )
}

function RefundForm({ payment, centerId, busy, refund, onClose }: { payment: Payment; centerId: number; busy: boolean; refund: ReturnType<typeof useRefundPaymentMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const error = formState.errors.reason?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => refund({ centerId, id: payment.id, reason: v.reason.trim() }).unwrap(), e => applyServerErrors(e, setError, ['reason']), t('common.saveError'))
    if (!res) return
    toast.success(t('cash.refund.done', { receipt: payment.receiptNo }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-amber-200 bg-amber-50 p-3 text-[11px] leading-relaxed text-amber-900">{t('cash.refund.note')}</p>
      <Field label={t('users.reason')} htmlFor="refund-reason" required error={error}>
        <textarea rows={2} autoFocus className={inputClass(error)} {...fieldAria('refund-reason', error)} {...register('reason', { onChange: () => clearErrors('reason') })} />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} danger submit={t('cash.refund.submit')} />
    </form>
  )
}
