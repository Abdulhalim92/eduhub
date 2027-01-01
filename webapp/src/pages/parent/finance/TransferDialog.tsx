/* Заявка о переводе (CTR-FIN-065, BR-053, сценарий 23): родитель перевёл деньги на кошелёк или карту сотрудника центра
   и сообщает месяц (из начисления), сумму, номер транзакции, последние 4 цифры карты или кошелька и дату перевода.
   Заявка не платёж, пока центр её не подтвердил. Номер транзакции, уже внесённый в центре, сервер отклоняет (TX_DUPLICATE,
   BR-033) — текст показываем под полем номера. Ключ идемпотентности — по содержимому заявки. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { isoDay, today, useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { usePayloadIdempotency } from '@/lib/idempotency'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import type { Charge } from '@/pages/learner/types'
import { useChildCreateTransferMutation } from '../api/parentApi'
import { amountProblem, dateProblem, last4Problem, TX_MAX, txProblem } from './payments'

type Form = { amount: string; txNo: string; cardLast4: string; transferredOn: string }
const ORDER: (keyof Form)[] = ['amount', 'txNo', 'cardLast4', 'transferredOn']

export function TransferDialog({ sid, charge, onClose, onSent }: { sid: number; charge: Charge; onClose: () => void; onSent: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const idem = usePayloadIdempotency()
  const [create, { isLoading }] = useChildCreateTransferMutation()
  const max = isoDay(today())
  const { register, handleSubmit, setError, formState } = useForm<Form>({
    defaultValues: { amount: String(charge.outstanding), txNo: '', cardLast4: '', transferredOn: max },
  })
  const err = formState.errors

  const onSubmit = handleSubmit(async f => {
    const a = amountProblem(f.amount)
    const tx = txProblem(f.txNo)
    const day = dateProblem(f.transferredOn, max)
    const problems: Partial<Record<keyof Form, string>> = {
      amount: a.problem && t(`parent.pay.amount.${a.problem}`),
      txNo: tx && t(`parent.transfer.tx.${tx}`, { max: TX_MAX }),
      cardLast4: last4Problem(f.cardLast4) && t('parent.transfer.last4Error'),
      transferredOn: day && t(`parent.transfer.dateError.${day}`),
    }
    const bad = ORDER.filter(k => problems[k])
    if (bad.length) return bad.forEach((k, i) => setError(k, { message: problems[k] }, { shouldFocus: i === 0 }))
    const body = { groupId: charge.groupId, period: charge.period, amount: a.value!, txNo: f.txNo.trim(), cardLast4: f.cardLast4.trim(), transferredOn: f.transferredOn }
    const ok = await submitForm(
      () => create({ sid, idempotencyKey: idem.keyFor(body), ...body }).unwrap(),
      e => {
        if (isApiError(e) && e.code === 'TX_DUPLICATE') {
          setError('txNo', { message: e.message }, { shouldFocus: true })
          return true
        }
        return applyServerErrors(e, setError, ORDER)
      },
      t('parent.transfer.error'),
    )
    if (ok === undefined) return
    idem.reset()
    toast.success(t('parent.transfer.sent'))
    onSent()
  })

  return (
    <FormDialog
      open
      busy={isLoading}
      onClose={onClose}
      title={t('parent.transfer.title')}
      text={t('parent.pay.text', { month: dates.period(charge.period), group: charge.groupName ?? '', outstanding: formatMoney(charge.outstanding) })}
    >
      <form onSubmit={onSubmit} className="flex flex-col gap-4" noValidate>
        <Field label={t('parent.transfer.amount')} htmlFor="tr-amount" required error={err.amount?.message}>
          <input {...register('amount')} {...fieldAria('tr-amount', err.amount?.message)} inputMode="decimal" autoComplete="off" className={inputClass(err.amount)} />
        </Field>
        <Field label={t('parent.transfer.txNo')} htmlFor="tr-tx" required hint={t('parent.transfer.txHint')} error={err.txNo?.message}>
          <input {...register('txNo')} {...fieldAria('tr-tx', err.txNo?.message, true)} maxLength={TX_MAX} autoComplete="off" className={inputClass(err.txNo)} />
        </Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label={t('parent.transfer.last4')} htmlFor="tr-last4" required error={err.cardLast4?.message}>
            <input
              {...register('cardLast4')}
              {...fieldAria('tr-last4', err.cardLast4?.message)}
              inputMode="numeric"
              maxLength={4}
              autoComplete="off"
              placeholder="1234"
              className={inputClass(err.cardLast4)}
            />
          </Field>
          <Field label={t('parent.transfer.date')} htmlFor="tr-date" required error={err.transferredOn?.message}>
            <input {...register('transferredOn')} {...fieldAria('tr-date', err.transferredOn?.message)} type="date" max={max} className={inputClass(err.transferredOn)} />
          </Field>
        </div>
        <p className="rounded-xl bg-slate-50 px-3 py-2 text-[11px] text-slate-600">{t('parent.transfer.note')}</p>
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('parent.transfer.submit')} busyLabel={t('parent.transfer.busy')} />
      </form>
    </FormDialog>
  )
}
