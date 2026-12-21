/* Оплата месяца баллами (CTR-FIN-030, BR-036). Курс обмена и лимиты знает только сервер: кратность курсу, не больше долга
   и половины стоимости месяца он проверяет сам и возвращает ошибку под полем. Клиент проверяет лишь целое число и свой баланс.
   Пока запрос идёт, кнопка заблокирована: повторное нажатие не спишет баллы дважды. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useDates } from '@/lib/dates'
import { formatMoney, formatNumber } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { usePayWithPointsMutation } from '../../api/studentApi'
import type { Charge } from '../../api/types'

type Form = { points: string }

export function PayPointsDialog({ charge, balance, onClose }: { charge: Charge; balance: number; onClose: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const [pay, paying] = usePayWithPointsMutation()
  const { register, handleSubmit, setError, formState } = useForm<Form>({ defaultValues: { points: '' } })
  const error = formState.errors.points?.message

  const onSubmit = handleSubmit(async ({ points }) => {
    const n = Number(points)
    if (!Number.isInteger(n) || n < 1) return setError('points', { message: t('student.pay.invalid') }, { shouldFocus: true })
    if (n > balance) return setError('points', { message: t('student.pay.tooMany', { balance: formatNumber(balance) }) }, { shouldFocus: true })
    const ok = await submitForm(
      () => pay({ groupId: charge.groupId, period: charge.period, points: n }).unwrap(),
      e => applyServerErrors(e, setError, ['points']),
      t('common.saveError'),
    )
    if (ok === undefined) return
    toast.success(t('student.pay.success'))
    onClose()
  })

  const busy = paying.isLoading
  return (
    <FormDialog
      open
      busy={busy}
      onClose={onClose}
      title={t('student.pay.title')}
      text={t('student.pay.text', { month: dates.period(charge.period), group: charge.groupName ?? '', outstanding: formatMoney(charge.outstanding) })}
    >
      <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
        <p className="rounded-xl bg-brand-subtle px-3 py-2 text-sm font-semibold text-brand">{t('student.pay.balance', { balance: formatNumber(balance) })}</p>
        <Field label={t('student.pay.points')} htmlFor="pay-points" required hint={t('student.pay.rules')} error={error}>
          <input
            {...register('points')}
            {...fieldAria('pay-points', error, true)}
            type="number"
            inputMode="numeric"
            min={1}
            max={balance}
            step={1}
            autoFocus
            className={inputClass(error)}
          />
        </Field>
        <FormFooter busy={busy} onCancel={onClose} submit={t('student.pay.submit')} busyLabel={t('student.pay.submitting')} />
      </form>
    </FormDialog>
  )
}
