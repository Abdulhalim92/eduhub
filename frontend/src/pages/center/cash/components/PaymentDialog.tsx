/* Приём оплаты (CTR-FIN-020, CTR-FIN-060): ученик и группа, назначение, сумма, способ (касса, терминал, карта, перевод сотруднику),
   скидка баллами. Для перевода сотруднику — номер транзакции, последние 4 цифры карты и дата (BR-033). Проверки — на сервере. */
import { Controller, useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { MonthPicker } from '@/global/components/MonthPicker'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { GroupStudentFields } from '@/features/cabinet/GroupStudentFields'
import { formatMoney, todayUtc } from '@/lib/format'
import { currentPeriod } from '@/lib/period'
import { getSession } from '@/lib/session'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCreatePaymentMutation } from '../api/cashApi'
import type { PaymentInput } from '../api/types'
import { FormSelect } from '@/global/components/Select'

const METHODS = ['cash', 'pos', 'card', 'p2p'] as const

type Values = {
  groupId: string
  studentId: string
  purpose: string
  amount: string
  method: (typeof METHODS)[number]
  period: string
  discountCoin: string
  txNo: string
  cardLast4: string
  p2pDate: string
}

export function PaymentDialog({ open, centerId, onClose }: { open: boolean; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [create, { isLoading }] = useCreatePaymentMutation()
  return (
    <FormDialog open={open} busy={isLoading} onClose={onClose} title={t('cash.pay.title')} text={t('cash.pay.text')}>
      {open && <PaymentForm centerId={centerId} busy={isLoading} create={create} onClose={onClose} />}
    </FormDialog>
  )
}

function PaymentForm({ centerId, busy, create, onClose }: { centerId: number; busy: boolean; create: ReturnType<typeof useCreatePaymentMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const today = todayUtc()
  const { register, handleSubmit, setValue, setError, clearErrors, control, formState } = useForm<Values>({
    defaultValues: { groupId: '', studentId: '', purpose: t('cash.pay.purposeDefault'), amount: '', method: 'cash', period: currentPeriod(), discountCoin: '0', txNo: '', cardLast4: '', p2pDate: today },
  })
  const e = formState.errors
  const [groupId, studentId, method] = useWatch({ control, name: ['groupId', 'studentId', 'method'] })
  const onSubmit = handleSubmit(async v => {
    const body: PaymentInput = {
      studentId: Number(v.studentId) || 0,
      groupId: v.groupId ? Number(v.groupId) : null,
      purpose: v.purpose.trim(),
      amount: v.amount === '' ? 0 : Number(v.amount),
      method: v.method,
      lessons: 0,
      discountCoin: Number(v.discountCoin) || 0,
      cashierName: getSession()?.name ?? '',
      ...(v.groupId && v.period ? { period: v.period } : {}),
      ...(v.method === 'p2p' ? { txNo: v.txNo.trim(), cardLast4: v.cardLast4.trim(), p2pDate: v.p2pDate } : {}),
    }
    const res = await submitForm(
      () => create({ centerId, ...body }).unwrap(),
      err => applyServerErrors(err, setError, ['studentId', 'groupId', 'period', 'purpose', 'amount', 'method', 'discountCoin', 'txNo', 'cardLast4', 'p2pDate']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('cash.pay.done', { receipt: res.receiptNo, amount: formatMoney(res.final) }))
    if (res.overpay) toast.info(t('cash.pay.overpay', { amount: formatMoney(res.overpay) }))
    onClose()
  })
  const reg = (k: keyof Values) => ({ className: inputClass(e[k]), ...fieldAria(`pay-${k}`, e[k]?.message), ...register(k, { onChange: () => clearErrors(k) }) })
  const sel = (k: Parameters<typeof reg>[0]) => ({ control, name: k, onValueChange: () => clearErrors(k), ...fieldAria(`pay-${k}`, e[k]?.message) })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <GroupStudentFields
        centerId={centerId}
        groupId={groupId}
        studentId={studentId}
        onGroup={id => setValue('groupId', id)}
        onStudent={id => {
          setValue('studentId', id)
          clearErrors('studentId')
        }}
        errors={{ groupId: e.groupId?.message, studentId: e.studentId?.message }}
        groupRequired={false}
      />
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <Field label={t('cash.pay.purpose')} htmlFor="pay-purpose" required error={e.purpose?.message}>
          <input {...reg('purpose')} />
        </Field>
        <Field label={t('cash.pay.period')} htmlFor="pay-period" hint={groupId ? t('cash.pay.periodHint') : t('cash.pay.periodNoGroup')} error={e.period?.message}>
          <Controller
            control={control}
            name="period"
            render={({ field }) => (
              <MonthPicker
                value={field.value}
                onChange={v => {
                  field.onChange(v)
                  clearErrors('period')
                }}
                disabled={!groupId}
                size="large"
                error={!!e.period}
                className="w-full"
                {...fieldAria('pay-period', e.period?.message, true)}
              />
            )}
          />
        </Field>
      </div>
      <div className="grid grid-cols-2 gap-4">
        <Field label={t('cash.pay.amount')} htmlFor="pay-amount" required error={e.amount?.message}>
          <input type="number" inputMode="numeric" {...reg('amount')} />
        </Field>
        <Field label={t('cash.pay.discountCoin')} htmlFor="pay-discountCoin" hint={t('cash.pay.discountHint')} error={e.discountCoin?.message}>
          <input type="number" inputMode="numeric" {...reg('discountCoin')} />
        </Field>
      </div>
      <Field label={t('cash.pay.method')} htmlFor="pay-method" required error={e.method?.message}>
        <FormSelect {...sel('method')}>
          {METHODS.map(m => (
            <option key={m} value={m}>
              {t(`cash.methods.${m}`)}
            </option>
          ))}
        </FormSelect>
      </Field>
      {method === 'p2p' && (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
          <Field label={t('cash.pay.txNo')} htmlFor="pay-txNo" required error={e.txNo?.message}>
            <input {...reg('txNo')} />
          </Field>
          <Field label={t('cash.pay.cardLast4')} htmlFor="pay-cardLast4" required error={e.cardLast4?.message}>
            <input inputMode="numeric" maxLength={4} {...reg('cardLast4')} />
          </Field>
          <Field label={t('cash.pay.p2pDate')} htmlFor="pay-p2pDate" required error={e.p2pDate?.message}>
            <input type="date" {...reg('p2pDate')} />
          </Field>
        </div>
      )}
      <FormFooter busy={busy} onCancel={onClose} submit={t('cash.pay.submit')} />
    </form>
  )
}
