/* Смена кассы (CTR-FIN-040): открытие с именем кассира и закрытие с пересчётом наличных; после закрытия — Z-отчёт. */
import { useState } from 'react'
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/components/Field'
import { FormDialog, FormFooter } from '@/components/FormDialog'
import { fieldAria, inputClass } from '@/components/form-styles'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'
import { formatMoney, formatNumber } from '@/lib/format'
import { getSession } from '@/lib/session'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCloseShiftMutation, useOpenShiftMutation } from '../api/cashApi'
import type { Shift, ZReport } from '../api/types'
import { rememberShift } from '../use-current-shift'

export function OpenShiftDialog({ open, centerId, onClose }: { open: boolean; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [openShift, { isLoading }] = useOpenShiftMutation()
  return (
    <FormDialog open={open} busy={isLoading} onClose={onClose} title={t('cash.shift.openTitle')} text={t('cash.shift.openText')}>
      {open && <OpenForm centerId={centerId} busy={isLoading} openShift={openShift} onClose={onClose} />}
    </FormDialog>
  )
}

function OpenForm({ centerId, busy, openShift, onClose }: { centerId: number; busy: boolean; openShift: ReturnType<typeof useOpenShiftMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { cashierName: getSession()?.name ?? '' } })
  const error = formState.errors.cashierName?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => openShift({ centerId, cashierName: v.cashierName.trim() }).unwrap(), e => applyServerErrors(e, setError, ['cashierName']), t('common.saveError'))
    if (!res) return
    rememberShift(centerId, res.id)
    toast.success(t('cash.shift.opened'))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('cash.shift.cashier')} htmlFor="shift-cashier" required error={error}>
        <input className={inputClass(error)} {...fieldAria('shift-cashier', error)} {...register('cashierName', { onChange: () => clearErrors('cashierName') })} />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('cash.shift.open')} />
    </form>
  )
}

export function CloseShiftDialog({ shift, centerId, onClose }: { shift: Shift | null; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [closeShift, { isLoading }] = useCloseShiftMutation()
  const [report, setReport] = useState<ZReport | null>(null)
  const close = () => {
    setReport(null)
    onClose()
  }
  return (
    <FormDialog open={!!shift || !!report} busy={isLoading} onClose={close} title={report ? t('cash.shift.zTitle') : t('cash.shift.closeTitle')} text={shift?.cashierName ?? report?.shift.cashierName}>
      {report ? (
        <Z report={report} onDone={close} />
      ) : (
        shift && <CloseForm key={shift.id} shift={shift} centerId={centerId} busy={isLoading} closeShift={closeShift} onClosed={setReport} onCancel={close} />
      )}
    </FormDialog>
  )
}

function CloseForm({
  shift,
  centerId,
  busy,
  closeShift,
  onClosed,
  onCancel,
}: {
  shift: Shift
  centerId: number
  busy: boolean
  closeShift: ReturnType<typeof useCloseShiftMutation>[0]
  onClosed: (r: ZReport) => void
  onCancel: () => void
}) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { countedCash: '' } })
  const error = formState.errors.countedCash?.message
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(
      () => closeShift({ centerId, id: shift.id, countedCash: v.countedCash === '' ? null : Number(v.countedCash) }).unwrap(),
      e => applyServerErrors(e, setError, ['countedCash']),
      t('common.saveError'),
    )
    if (!res) return
    rememberShift(centerId, null)
    onClosed(res)
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('cash.shift.counted')} htmlFor="shift-counted" optional hint={t('cash.shift.countedHint')} error={error}>
        <input type="number" inputMode="numeric" className={inputClass(error)} {...fieldAria('shift-counted', error, true)} {...register('countedCash', { onChange: () => clearErrors('countedCash') })} />
      </Field>
      <FormFooter busy={busy} onCancel={onCancel} submit={t('cash.shift.close')} />
    </form>
  )
}

function Z({ report: r, onDone }: { report: ZReport; onDone: () => void }) {
  const { t } = useTranslation()
  const row = (label: string, value: string) => (
    <div className="flex justify-between gap-3 border-b border-slate-100 py-1.5 text-xs">
      <dt className="text-slate-500">{label}</dt>
      <dd className="font-semibold text-heading tabular-nums">{value}</dd>
    </div>
  )
  return (
    <div className="flex flex-col gap-4">
      <dl>
        {row(t('cash.methods.cash'), formatMoney(r.cash))}
        {row(t('cash.methods.pos'), formatMoney(r.pos))}
        {row(t('cash.methods.card'), formatMoney(r.card))}
        {row(t('cash.shift.gross'), formatMoney(r.gross))}
        {row(t('cash.shift.refunds'), formatMoney(r.refunds))}
        {row(t('cash.shift.net'), formatMoney(r.net))}
        {row(t('cash.shift.count'), t('cash.shift.countValue', { payments: formatNumber(r.payments), refunded: formatNumber(r.refunded) }))}
      </dl>
      <DialogFooter>
        <Button size="lg" onClick={onDone}>
          {t('cash.shift.done')}
        </Button>
      </DialogFooter>
    </div>
  )
}
