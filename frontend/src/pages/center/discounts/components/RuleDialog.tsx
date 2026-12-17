/* Новое правило скидки: название, вид (процент или сумма), значение, срок действия. Ошибки сервера — под полями. */
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { useCreateDiscountRuleMutation } from '@/features/discounts/api/discountsApi'
import type { DiscountKind } from '@/features/discounts/api/types'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { FormSelect } from '@/global/components/Select'

type Values = { name: string; kind: DiscountKind; percent: string; amount: string; validUntil: string }

export function RuleDialog({ open, centerId, onClose }: { open: boolean; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const [create, { isLoading }] = useCreateDiscountRuleMutation()
  return (
    <FormDialog open={open} busy={isLoading} onClose={onClose} title={t('discounts.dialogs.rule')} text={t('discounts.dialogs.ruleText')}>
      {open && <RuleForm centerId={centerId} busy={isLoading} create={create} onClose={onClose} />}
    </FormDialog>
  )
}

function RuleForm({ centerId, busy, create, onClose }: { centerId: number; busy: boolean; create: ReturnType<typeof useCreateDiscountRuleMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, control, formState } = useForm<Values>({ defaultValues: { name: '', kind: 'percent', percent: '10', amount: '', validUntil: '' } })
  const e = formState.errors
  const kind = useWatch({ control, name: 'kind' })
  const onSubmit = handleSubmit(async v => {
    const body = {
      name: v.name.trim(),
      kind: v.kind,
      percent: v.kind === 'percent' ? Number(v.percent) || 0 : 0,
      amount: v.kind === 'fixed' ? Number(v.amount) || 0 : 0,
      // конец выбранного дня по местному времени — иначе «до 31 декабря» превращается в «до 1 января»
      validUntil: v.validUntil ? new Date(`${v.validUntil}T23:59:59`).toISOString() : null,
    }
    const res = await submitForm(() => create({ centerId, ...body }).unwrap(), err => applyServerErrors(err, setError, ['name', 'kind', 'percent', 'amount', 'validUntil']), t('common.saveError'))
    if (!res) return
    toast.success(t('discounts.ruleCreated', { name: res.name }))
    onClose()
  })
  const reg = (k: keyof Values) => ({ className: inputClass(e[k]), ...fieldAria(`dr-${k}`, e[k]?.message), ...register(k, { onChange: () => clearErrors(k) }) })
  const sel = (k: Parameters<typeof reg>[0]) => ({ control, name: k, onValueChange: () => clearErrors(k), ...fieldAria(`dr-${k}`, e[k]?.message) })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('discounts.fields.name')} htmlFor="dr-name" required error={e.name?.message}>
        <input placeholder={t('discounts.fields.namePlaceholder')} {...reg('name')} />
      </Field>
      <div className="grid grid-cols-2 gap-4">
        <Field label={t('discounts.fields.kind')} htmlFor="dr-kind" required error={e.kind?.message}>
          <FormSelect {...sel('kind')}>
            <option value="percent">{t('discounts.kinds.percent')}</option>
            <option value="fixed">{t('discounts.kinds.fixed')}</option>
          </FormSelect>
        </Field>
        {kind === 'percent' ? (
          <Field label={t('discounts.fields.percent')} htmlFor="dr-percent" required error={e.percent?.message}>
            <input type="number" inputMode="numeric" {...reg('percent')} />
          </Field>
        ) : (
          <Field label={t('discounts.fields.amount')} htmlFor="dr-amount" required error={e.amount?.message}>
            <input type="number" inputMode="numeric" {...reg('amount')} />
          </Field>
        )}
      </div>
      <Field label={t('discounts.fields.validUntil')} htmlFor="dr-validUntil" optional hint={t('discounts.fields.validUntilHint')} error={e.validUntil?.message}>
        <input type="date" {...reg('validUntil')} />
      </Field>
      <FormFooter busy={busy} onCancel={onClose} submit={t('discounts.dialogs.ruleSubmit')} />
    </form>
  )
}
