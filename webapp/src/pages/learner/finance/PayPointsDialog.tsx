/* Оплата месяца баллами (CTR-FIN-030, BR-036). Лимиты считает сервер: maxPoints начисления — меньшее из активных баллов,
   остатка лимита 50 % месяца и долга, кратное курсу; правила он проверяет и при оплате (ошибка под полем). Поле сразу содержит
   maxPoints, шаг ввода — курс coinRate; клиент проверяет целое, кратность и предел (lib/points). Отправка — параметром:
   ученик платит своими баллами, родитель — баллами ребёнка.
   Пока запрос идёт, кнопка заблокирована; ключ идемпотентности живёт, пока открыт диалог: повтор после сетевой ошибки
   не спишет баллы дважды. */
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useDates } from '@/lib/dates'
import { formatMoney, formatNumber } from '@/lib/format'
import { useIdempotencyKey } from '@/lib/idempotency'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { payLimit, payStep, pointsProblem, pointsToSomoni, suggestedPoints } from '../lib/points'
import type { Charge, PayPointsRequest } from '../types'

/** Отправка оплаты баллами: pay — запрос с ключом идемпотентности (unwrap), busy — запрос идёт. */
export type PayPoints = { pay: (req: PayPointsRequest & { idempotencyKey: string }) => Promise<unknown>; busy: boolean }

type Form = { points: string }

export function PayPointsDialog({ charge, balance, pay, onClose }: { charge: Charge; balance: number; pay: PayPoints; onClose: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const idem = useIdempotencyKey()
  const { register, handleSubmit, setError, formState, control } = useForm<Form>({ defaultValues: { points: String(suggestedPoints(charge, balance) || '') } })
  const error = formState.errors.points?.message
  const limit = payLimit(charge, balance)
  const step = payStep(charge)
  const typed = Number(useWatch({ control, name: 'points' }))

  const onSubmit = handleSubmit(async ({ points }) => {
    const n = Number(points)
    const problem = pointsProblem(n, charge, balance)
    if (problem === 'invalid') return setError('points', { message: t('student.pay.invalid') }, { shouldFocus: true })
    if (problem === 'step') return setError('points', { message: t('student.pay.step', { step: formatNumber(step) }) }, { shouldFocus: true })
    if (problem === 'overLimit') return setError('points', { message: t('student.pay.overLimit', { max: formatNumber(limit) }) }, { shouldFocus: true })
    const ok = await submitForm(
      () => pay.pay({ groupId: charge.groupId, period: charge.period, points: n, idempotencyKey: idem.key }),
      e => applyServerErrors(e, setError, ['points']),
      t('common.saveError'),
    )
    if (ok === undefined) return
    idem.renew()
    toast.success(t('student.pay.success'))
    onClose()
  })

  const busy = pay.busy
  return (
    <FormDialog
      open
      busy={busy}
      onClose={onClose}
      title={t('student.pay.title')}
      text={t('student.pay.text', { month: dates.period(charge.period), group: charge.groupName ?? '', outstanding: formatMoney(charge.outstanding) })}
    >
      <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
        <p className="rounded-xl bg-brand-subtle px-3 py-2 text-sm font-semibold text-brand">
          {t('student.pay.balance', { balance: formatNumber(balance) })}
          <span className="block text-xs font-normal">{t('student.pay.max', { max: formatNumber(limit) })}</span>
          <span className="block text-xs font-normal">{t('student.pay.rate', { rate: formatNumber(step) })}</span>
        </p>
        <Field
          label={t('student.pay.points')}
          htmlFor="pay-points"
          required
          hint={Number.isInteger(typed) && typed > 0 && typed % step === 0 ? t('student.pay.equals', { amount: formatMoney(pointsToSomoni(typed, charge)) }) : t('student.pay.rules')}
          error={error}
        >
          <input
            {...register('points')}
            {...fieldAria('pay-points', error, true)}
            type="number"
            inputMode="numeric"
            min={step}
            max={limit}
            step={step}
            autoFocus
            className={inputClass(error)}
          />
        </Field>
        <FormFooter busy={busy} onCancel={onClose} submit={t('student.pay.submit')} busyLabel={t('student.pay.submitting')} />
      </form>
    </FormDialog>
  )
}
