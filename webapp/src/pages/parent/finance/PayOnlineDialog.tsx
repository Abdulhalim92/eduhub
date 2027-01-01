/* Оплата месяца картой через эквайринг центра (CTR-FIN-060, сценарий 25). Кнопку показывает экран, только если у центра
   подключён эквайринг (onlinePay ребёнка). Сумма — весь остаток долга или его часть от 1 сомони. Сервер создаёт намерение
   оплаты; страница провайдера открывается в новой вкладке, а здесь — статус оплаты, который обновляется сам.
   Вкладку открываем сразу по нажатию (иначе браузер заблокирует её как всплывающее окно), адрес подставляем после ответа.
   Ключ идемпотентности — по начислению и сумме: повтор после сетевой ошибки не создаст второе намерение. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { usePayloadIdempotency } from '@/lib/idempotency'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import type { Charge } from '@/pages/learner/types'
import { useChildPayOnlineMutation } from '../api/parentApi'
import { amountProblem } from './payments'

type Form = { amount: string }

export function PayOnlineDialog({ sid, charge, onClose }: { sid: number; charge: Charge; onClose: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const navigate = useNavigate()
  const idem = usePayloadIdempotency()
  const [payOnline, { isLoading }] = useChildPayOnlineMutation()
  const { register, handleSubmit, setError, formState } = useForm<Form>({ defaultValues: { amount: String(charge.outstanding) } })
  const error = formState.errors.amount?.message

  const onSubmit = handleSubmit(async ({ amount }) => {
    const r = amountProblem(amount, charge.outstanding)
    if (r.problem) return setError('amount', { message: t(`parent.pay.amount.${r.problem}`, { max: formatMoney(charge.outstanding) }) }, { shouldFocus: true })
    const win = window.open('', '_blank')
    const intent = await submitForm(
      () => payOnline({ sid, cid: charge.id, amount: r.value, idempotencyKey: idem.keyFor({ cid: charge.id, amount: r.value }) }).unwrap(),
      e => applyServerErrors(e, setError, ['amount']),
      t('parent.pay.error'),
    )
    if (!intent) {
      win?.close()
      return
    }
    idem.reset()
    if (win && intent.redirectUrl) {
      win.opener = null
      win.location.href = intent.redirectUrl
    } else win?.close()
    navigate(`/parent/finance/payments/${intent.id}?child=${sid}`)
  })

  return (
    <FormDialog
      open
      busy={isLoading}
      onClose={onClose}
      title={t('parent.pay.title')}
      text={t('parent.pay.text', { month: dates.period(charge.period), group: charge.groupName ?? '', outstanding: formatMoney(charge.outstanding) })}
    >
      <form onSubmit={onSubmit} className="flex flex-col gap-4" noValidate>
        <Field label={t('parent.pay.amountLabel')} htmlFor="pay-amount" required hint={t('parent.pay.amountHint')} error={error}>
          <input {...register('amount')} {...fieldAria('pay-amount', error, true)} inputMode="decimal" autoComplete="off" className={inputClass(error)} />
        </Field>
        <p className="rounded-xl bg-slate-50 px-3 py-2 text-[11px] text-slate-600">{t('parent.pay.note')}</p>
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('parent.pay.submit')} busyLabel={t('parent.pay.busy')} />
      </form>
    </FormDialog>
  )
}
