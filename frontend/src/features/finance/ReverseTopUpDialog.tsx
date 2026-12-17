/* «Сторно пополнения» (PLT-BAL-030, BR-010): ошибочное пополнение исправляется сторнирующей проводкой с обязательной причиной,
   исходная запись остаётся в журнале. Сторно невозможно, если средства уже израсходованы, — проверяет сервер. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { formatDay, formatMoney } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useReverseTopUpMutation } from './api/financeApi'
import type { LedgerEntry } from './api/types'

type Props = { centerId: number; balance: number; entry: LedgerEntry | null; onClose: () => void }

export function ReverseTopUpDialog({ centerId, balance, entry, onClose }: Props) {
  const { t } = useTranslation()
  const [reverse, { isLoading }] = useReverseTopUpMutation()
  return (
    <FormDialog open={!!entry} busy={isLoading} onClose={onClose} title={t('reverse.title')} text={t('reverse.text')}>
      {entry && <ReverseForm key={entry.id} centerId={centerId} balance={balance} entry={entry} busy={isLoading} reverse={reverse} onClose={onClose} />}
    </FormDialog>
  )
}

type FormProps = Omit<Props, 'entry'> & { entry: LedgerEntry; busy: boolean; reverse: ReturnType<typeof useReverseTopUpMutation>[0] }

function ReverseForm({ centerId, balance, entry, busy, reverse, onClose }: FormProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => reverse({ centerId, entryId: entry.id, reason: v.reason.trim() }).unwrap(),
      // средства пополнения уже израсходованы — общее сообщение сервера тостом (с суммами)
      err => applyServerErrors(err, setError, ['reason']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('reverse.done', { amount: formatMoney(entry.amount), balance: formatMoney(res.balance) }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <div className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] text-slate-600">
        <p className="font-semibold text-heading">
          {t('reverse.entry', { date: formatDay(entry.at), amount: formatMoney(entry.amount) })}
          {entry.reference && ` · ${entry.reference}`}
        </p>
        {/* сторно не уводит баланс в минус (ledger.Reverse): если средств меньше суммы пополнения — предупреждаем заранее */}
        {balance >= entry.amount ? (
          <p className="mt-1">{t('reverse.preview', { before: formatMoney(balance), after: formatMoney(balance - entry.amount) })}</p>
        ) : (
          <p className="mt-1 text-rose-600">{t('reverse.spent', { balance: formatMoney(balance) })}</p>
        )}
      </div>
      <Field label={t('reverse.reason')} htmlFor="rev-reason" required hint={t('reverse.reasonHint')} error={e.reason?.message}>
        <textarea
          rows={2}
          placeholder={t('reverse.reasonPlaceholder')}
          className={inputClass(e.reason)}
          {...fieldAria('rev-reason', e.reason?.message, true)}
          {...register('reason', { onChange: () => clearErrors('reason') })}
        />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('reverse.submit')} busyLabel={t('reverse.submitting')} danger />
    </form>
  )
}
