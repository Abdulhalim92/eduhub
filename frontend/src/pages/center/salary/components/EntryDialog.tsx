/* Ручная запись зарплаты (CTR-PAY-030): аванс, штраф или премия преподавателю за месяц с обязательной причиной.
   Проверки — на сервере (вид, причина, сумма от 1 сомони, преподаватель центра); ошибки — под полями. Запись попадает в журнал центра. */
import { Controller, useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { ChoiceCard } from '@/global/components/ChoiceCard'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { MonthPicker } from '@/global/components/MonthPicker'
import { FormSelect } from '@/global/components/Select'
import { formatMoney } from '@/lib/format'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCreateEntryMutation } from '../api/salaryApi'
import type { SalaryEntryKind, Teacher } from '../api/types'

const KINDS: SalaryEntryKind[] = ['bonus', 'advance', 'fine']

type Props = { open: boolean; centerId: number; teachers: Teacher[]; teacherId?: number; period: string; onClose: () => void }

export function EntryDialog({ open, centerId, teachers, teacherId, period, onClose }: Props) {
  const { t } = useTranslation()
  return (
    <FormDialog open={open} busy={false} onClose={onClose} title={t('salary.entries.dialogTitle')} text={t('salary.entries.dialogText')}>
      {open && <EntryForm centerId={centerId} teachers={teachers} teacherId={teacherId} period={period} onClose={onClose} />}
    </FormDialog>
  )
}

type Values = { teacherId: string; kind: SalaryEntryKind; amount: string; period: string; reason: string }

function EntryForm({ centerId, teachers, teacherId, period, onClose }: Omit<Props, 'open'>) {
  const { t } = useTranslation()
  const [create, { isLoading }] = useCreateEntryMutation()
  const active = teachers.filter(x => x.active)
  const { register, handleSubmit, setError, clearErrors, setValue, control, formState } = useForm<Values>({
    defaultValues: { teacherId: String(teacherId ?? active[0]?.id ?? ''), kind: 'bonus', amount: '', period, reason: '' },
  })
  const e = formState.errors
  const [kind, amount] = useWatch({ control, name: ['kind', 'amount'] })
  const reg = (k: 'amount' | 'reason') => ({ className: inputClass(e[k]), ...fieldAria(`se-${k}`, e[k]?.message), ...register(k, { onChange: () => clearErrors(k) }) })

  const onSubmit = handleSubmit(async v => {
    const body = { centerId, teacherId: Number(v.teacherId), kind: v.kind, amount: v.amount === '' ? 0 : Number(v.amount), period: v.period, reason: v.reason.trim() }
    const res = await submitForm(() => create(body).unwrap(), err => applyServerErrors(err, setError, ['teacherId', 'kind', 'amount', 'period', 'reason']), t('common.saveError'))
    if (!res) return
    toast.success(t('salary.entries.added', { kind: t(`salary.kinds.${res.kind}`), amount: formatMoney(res.amount) }))
    onClose()
  })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <div className="grid gap-4 sm:grid-cols-2">
        <Field label={t('salary.fields.teacher')} htmlFor="se-teacherId" required error={e.teacherId?.message} hint={active.length ? undefined : t('salary.dialog.noTeachers')}>
          <FormSelect control={control} name="teacherId" onValueChange={() => clearErrors('teacherId')} {...fieldAria('se-teacherId', e.teacherId?.message)}>
            {active.map(x => (
              <option key={x.id} value={x.id}>
                {x.name}
              </option>
            ))}
          </FormSelect>
        </Field>
        <Field label={t('salary.entries.period')} htmlFor="se-period" required error={e.period?.message}>
          <Controller
            control={control}
            name="period"
            render={({ field }) => (
              <MonthPicker
                size="large"
                className="w-full"
                value={field.value}
                onChange={v => {
                  field.onChange(v)
                  clearErrors('period')
                }}
                {...fieldAria('se-period', e.period?.message)}
                error={!!e.period}
              />
            )}
          />
        </Field>
      </div>
      <fieldset className="flex flex-col gap-2">
        <legend className="mb-2 text-xs font-semibold text-heading">{t('salary.columns.kind')}</legend>
        <div role="radiogroup" aria-label={t('salary.columns.kind')} className="grid gap-2 sm:grid-cols-3">
          {KINDS.map(x => (
            <ChoiceCard
              key={x}
              checked={kind === x}
              onSelect={() => {
                setValue('kind', x)
                clearErrors('kind')
              }}
              title={t(`salary.kinds.${x}`)}
            >
              {t(`salary.kindHints.${x}`)}
            </ChoiceCard>
          ))}
        </div>
        {e.kind?.message && <p className="text-[11px] text-rose-600">{e.kind.message}</p>}
      </fieldset>
      <Field label={t('salary.entries.amount')} htmlFor="se-amount" required error={e.amount?.message}>
        <input type="number" inputMode="numeric" min={1} placeholder="0" {...reg('amount')} />
      </Field>
      <Field label={t('salary.entries.reason')} htmlFor="se-reason" required error={e.reason?.message}>
        <textarea rows={2} placeholder={t('salary.entries.reasonPlaceholder')} {...reg('reason')} />
      </Field>
      {Number(amount) > 0 && (
        <p className="rounded-xl border border-slate-200 bg-slate-50 p-3 text-[11px] leading-relaxed text-slate-600">
          {t(kind === 'bonus' ? 'salary.entries.previewPlus' : 'salary.entries.previewMinus', { amount: formatMoney(Number(amount)) })}
        </p>
      )}
      <FormFooter busy={isLoading} onCancel={onClose} submit={t('salary.entries.submit')} />
    </form>
  )
}
