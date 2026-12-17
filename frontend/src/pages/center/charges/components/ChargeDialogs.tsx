/* Диалоги начислений: начисление вручную, ежемесячное начисление по ценам групп, исправление с причиной,
   оплата месяца баллами, перенос долга в другую группу. Ошибки сервера — под полями. */
import type { ReactNode } from 'react'
import { Controller, useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { MonthPicker } from '@/global/components/MonthPicker'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useGetGroupDirectoryQuery } from '@/features/cabinet/api/directoryApi'
import { GroupStudentFields } from '@/features/cabinet/GroupStudentFields'
import { useNames } from '@/features/cabinet/use-names'
import { formatMoney, formatNumber } from '@/lib/format'
import { periodLabel } from '@/lib/period'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCorrectChargeMutation, useCreateChargeMutation, useGenerateChargesMutation, usePayWithPointsMutation, useTransferDebtMutation } from '../api/chargesApi'
import type { Charge } from '../api/types'
import { FormSelect } from '@/global/components/Select'

export type ChargeDialog = { kind: 'create' } | { kind: 'generate' } | { kind: 'correct' | 'points' | 'transfer'; charge: Charge }

type Props = { dialog: ChargeDialog | null; centerId: number; period: string; onClose: () => void }

export function ChargeDialogs({ dialog, centerId, period, onClose }: Props) {
  const { t } = useTranslation()
  const names = useNames()
  const c = dialog && 'charge' in dialog ? dialog.charge : null
  const who = c ? `${names.student(c.studentId, c.studentName)} · ${names.group(c.groupId, c.groupName)} · ${periodLabel(c.period)}` : undefined
  const title = dialog ? t(`charges.dialogs.${dialog.kind}`) : ''
  const text = dialog?.kind === 'generate' ? t('charges.dialogs.generateText', { period: periodLabel(period) }) : dialog?.kind === 'create' ? t('charges.dialogs.createText') : who
  return (
    <FormDialog open={!!dialog} busy={false} onClose={onClose} title={title} text={text}>
      {dialog?.kind === 'create' && <CreateForm centerId={centerId} period={period} onClose={onClose} />}
      {dialog?.kind === 'generate' && <GenerateForm centerId={centerId} period={period} onClose={onClose} />}
      {dialog?.kind === 'correct' && <CorrectForm key={dialog.charge.id} centerId={centerId} charge={dialog.charge} onClose={onClose} />}
      {dialog?.kind === 'points' && <PointsForm key={dialog.charge.id} centerId={centerId} charge={dialog.charge} onClose={onClose} />}
      {dialog?.kind === 'transfer' && <TransferForm key={dialog.charge.id} centerId={centerId} charge={dialog.charge} onClose={onClose} />}
    </FormDialog>
  )
}

const Num = ({ id, error, reg, label, hint, required = true }: { id: string; error?: string; reg: object; label: string; hint?: ReactNode; required?: boolean }) => (
  <Field label={label} htmlFor={id} required={required} hint={hint} error={error}>
    <input type="number" inputMode="numeric" className={inputClass(error)} {...fieldAria(id, error, !!hint)} {...reg} />
  </Field>
)

function CreateForm({ centerId, period, onClose }: { centerId: number; period: string; onClose: () => void }) {
  const { t } = useTranslation()
  const [create, { isLoading }] = useCreateChargeMutation()
  const { register, handleSubmit, setValue, setError, clearErrors, control, formState } = useForm({ defaultValues: { groupId: '', studentId: '', period, amount: '', note: '' } })
  const e = formState.errors
  const [groupId, studentId] = useWatch({ control, name: ['groupId', 'studentId'] })
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => create({ centerId, studentId: Number(v.studentId) || 0, groupId: Number(v.groupId) || 0, period: v.period, amount: v.amount === '' ? 0 : Number(v.amount), note: v.note.trim() }).unwrap(),
      err => applyServerErrors(err, setError, ['studentId', 'groupId', 'period', 'amount', 'note']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('charges.created', { amount: formatMoney(res.total) }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <GroupStudentFields
        centerId={centerId}
        groupId={groupId}
        studentId={studentId}
        onGroup={id => setValue('groupId', id)}
        onStudent={id => setValue('studentId', id)}
        errors={{ groupId: e.groupId?.message, studentId: e.studentId?.message }}
      />
      <div className="grid grid-cols-2 gap-4">
        <Field label={t('charges.fields.period')} htmlFor="ch-period" required error={e.period?.message}>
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
                size="large"
                error={!!e.period}
                className="w-full"
                {...fieldAria('ch-period', e.period?.message)}
              />
            )}
          />
        </Field>
        <Num id="ch-amount" label={t('charges.fields.amount')} error={e.amount?.message} reg={register('amount', { onChange: () => clearErrors('amount') })} />
      </div>
      <Field label={t('charges.fields.note')} htmlFor="ch-note" optional error={e.note?.message}>
        <input className={inputClass(e.note)} {...fieldAria('ch-note', e.note?.message)} {...register('note')} />
      </Field>
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('charges.dialogs.createSubmit')} />
    </form>
  )
}

function GenerateForm({ centerId, period, onClose }: { centerId: number; period: string; onClose: () => void }) {
  const { t } = useTranslation()
  const [generate, { isLoading }] = useGenerateChargesMutation()
  const groups = useGetGroupDirectoryQuery(centerId).data ?? []
  const noPrice = groups.filter(g => !g.price).length
  const { control, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { period } })
  const error = formState.errors.period?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => generate({ centerId, period: v.period }).unwrap(), err => applyServerErrors(err, setError, ['period']), t('common.saveError'))
    if (!res) return
    toast.success(t('charges.generated', { count: res.created, period: periodLabel(v.period) }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">
        {t('charges.dialogs.generateNote')}
        {noPrice > 0 && <span className="mt-1 block text-amber-700">{t('charges.dialogs.noPrice', { count: noPrice })}</span>}
      </p>
      <Field label={t('charges.fields.period')} htmlFor="gen-period" required error={error}>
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
              size="large"
              error={!!error}
              className="w-full"
              {...fieldAria('gen-period', error)}
            />
          )}
        />
      </Field>
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('charges.dialogs.generateSubmit')} />
    </form>
  )
}

function CorrectForm({ centerId, charge, onClose }: { centerId: number; charge: Charge; onClose: () => void }) {
  const { t } = useTranslation()
  const [correct, { isLoading }] = useCorrectChargeMutation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { amount: String(charge.total), reason: '' } })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => correct({ centerId, id: charge.id, amount: v.amount === '' ? 0 : Number(v.amount), reason: v.reason.trim() }).unwrap(),
      err => applyServerErrors(err, setError, ['amount', 'reason']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('charges.corrected'))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Num id="cor-amount" label={t('charges.fields.newAmount')} hint={t('charges.fields.wasAmount', { amount: formatMoney(charge.total) })} error={e.amount?.message} reg={register('amount', { onChange: () => clearErrors('amount') })} />
      <Field label={t('users.reason')} htmlFor="cor-reason" required error={e.reason?.message}>
        <textarea rows={2} className={inputClass(e.reason)} {...fieldAria('cor-reason', e.reason?.message)} {...register('reason', { onChange: () => clearErrors('reason') })} />
      </Field>
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('common.save')} />
    </form>
  )
}

function PointsForm({ centerId, charge, onClose }: { centerId: number; charge: Charge; onClose: () => void }) {
  const { t } = useTranslation()
  const [pay, { isLoading }] = usePayWithPointsMutation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { points: '' } })
  const error = formState.errors.points?.message
  const onSubmit = handleSubmit(async v => {
    const ok = await submitForm(
      () => pay({ centerId, studentId: charge.studentId, groupId: charge.groupId, period: charge.period, points: Number(v.points) || 0 }).unwrap(),
      err => applyServerErrors(err, setError, ['points']),
      t('common.saveError'),
    )
    if (ok === undefined) return
    toast.success(t('charges.pointsPaid', { points: formatNumber(Number(v.points)) }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">{t('charges.dialogs.pointsNote', { amount: formatMoney(charge.outstanding) })}</p>
      <Num id="pts-points" label={t('charges.fields.points')} error={error} reg={register('points', { onChange: () => clearErrors('points') })} />
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('charges.dialogs.pointsSubmit')} />
    </form>
  )
}

function TransferForm({ centerId, charge, onClose }: { centerId: number; charge: Charge; onClose: () => void }) {
  const { t } = useTranslation()
  const [transfer, { isLoading }] = useTransferDebtMutation()
  const groups = (useGetGroupDirectoryQuery(centerId).data ?? []).filter(g => g.id !== charge.groupId)
  const { control, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { toGroupId: '' } })
  const error = formState.errors.toGroupId?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => transfer({ centerId, studentId: charge.studentId, fromGroupId: charge.groupId, toGroupId: Number(v.toGroupId) || 0 }).unwrap(),
      err => applyServerErrors(err, setError, ['toGroupId']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(t('charges.transferred', { count: res.transferred }))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">{t('charges.dialogs.transferNote')}</p>
      <Field label={t('charges.fields.toGroup')} htmlFor="tr-group" required error={error}>
        <FormSelect control={control} name="toGroupId" {...fieldAria('tr-group', error)} onValueChange={() => clearErrors('toGroupId')}>
          <option value="">{t('finance2.fields.chooseGroup')}</option>
          {groups.map(g => (
            <option key={g.id} value={g.id}>
              {g.name}
            </option>
          ))}
        </FormSelect>
      </Field>
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('charges.dialogs.transferSubmit')} />
    </form>
  )
}
