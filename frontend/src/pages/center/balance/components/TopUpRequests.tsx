/* Запросы центра на пополнение баланса (CTR-STL-010, Q-018): ожидающие запросы и диалог нового запроса.
   Деньги центр переводит платформе вне системы; пополняет баланс платформа и закрывает запрос — пополнение появится в журнале. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { TopUpRequestDto } from '@/features/finance/api/types'
import { formatDateTime, formatMoney } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { cn } from '@/lib/utils'
import { useRequestTopUpMutation } from '../api/balanceApi'

export function TopUpRequests({ items }: { items: TopUpRequestDto[] }) {
  const { t } = useTranslation()
  if (items.length === 0) return null
  return (
    <Panel className="flex flex-col gap-1 p-5 sm:p-6" aria-labelledby="topup-requests-title">
      <h2 id="topup-requests-title" className="text-sm font-bold text-heading">
        {t('balance.requests.title')}
      </h2>
      <ul className="divide-y divide-slate-100">
        {items.map(r => (
          <li key={r.id} className="flex flex-wrap items-center justify-between gap-3 py-3" aria-label={formatMoney(r.amount)}>
            <div className="min-w-0">
              <div className="text-xs font-bold text-heading tabular-nums">{formatMoney(r.amount)}</div>
              <div className="mt-0.5 text-[11px] text-slate-400">
                {formatDateTime(r.createdAt)}
                {r.note && ` · ${r.note}`}
              </div>
            </div>
            <StatusBadge tone="amber">{t('balance.requests.pending')}</StatusBadge>
          </li>
        ))}
      </ul>
      <p className="mt-2 text-[11px] text-slate-400">{t('balance.requests.note')}</p>
    </Panel>
  )
}

export function TopUpRequestDialog({ open, centerId, onClose }: { open: boolean; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [request, { isLoading }] = useRequestTopUpMutation()
  return (
    <FormDialog open={open} busy={isLoading} onClose={onClose} title={t('balance.requests.dialogTitle')} text={t('balance.requests.dialogText')}>
      {open && <RequestForm centerId={centerId} busy={isLoading} request={request} onClose={onClose} />}
    </FormDialog>
  )
}

type FormProps = { centerId: number; busy: boolean; request: ReturnType<typeof useRequestTopUpMutation>[0]; onClose: () => void }

function RequestForm({ centerId, busy, request, onClose }: FormProps) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { amount: '', note: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => request({ centerId, amount: v.amount === '' ? null : Number(v.amount), note: v.note.trim() }).unwrap(),
      err => applyServerErrors(err, setError, ['amount', 'note']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('balance.requests.sent', { amount: formatMoney(res.amount) }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('balance.requests.amount')} htmlFor="tur-amount" required error={e.amount?.message}>
        <input
          type="number"
          min={1}
          inputMode="numeric"
          placeholder="1000"
          className={cn(inputClass(e.amount), 'tabular-nums')}
          {...fieldAria('tur-amount', e.amount?.message, true)}
          {...register('amount', { onChange: () => clearErrors('amount') })}
        />
      </Field>
      <Field label={t('balance.requests.comment')} htmlFor="tur-note" optional error={e.note?.message}>
        <textarea
          rows={2}
          placeholder={t('balance.requests.commentPlaceholder')}
          className={inputClass(e.note)}
          {...fieldAria('tur-note', e.note?.message)}
          {...register('note', { onChange: () => clearErrors('note') })}
        />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('balance.requests.submit')} busyLabel={t('balance.requests.submitting')} />
    </form>
  )
}
