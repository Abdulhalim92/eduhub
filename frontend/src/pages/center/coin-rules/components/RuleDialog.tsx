/* Добавление и правка правила: название, область, порог среднего процента, награда в баллах. Ошибки сервера — под полями. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useCreateCoinRuleMutation, useUpdateCoinRuleMutation } from '../api/coinRulesApi'
import type { CoinRule } from '../api/types'
import { FormSelect } from '@/global/components/Select'

type Props = { open: boolean; centerId: number; scopes: Record<string, string>; rule?: CoinRule; onClose: () => void }

export function RuleDialog({ open, centerId, scopes, rule, onClose }: Props) {
  const { t } = useTranslation()
  const [create, c] = useCreateCoinRuleMutation()
  const [update, u] = useUpdateCoinRuleMutation()
  const busy = c.isLoading || u.isLoading
  return (
    <FormDialog open={open} busy={busy} onClose={onClose} title={rule ? t('coinRules.form.editTitle') : t('coinRules.form.addTitle')} text={t('coinRules.form.text')}>
      {open && <RuleForm key={rule?.id ?? 'new'} centerId={centerId} scopes={scopes} rule={rule} busy={busy} create={create} update={update} onClose={onClose} />}
    </FormDialog>
  )
}

type FormProps = Omit<Props, 'open'> & {
  busy: boolean
  create: ReturnType<typeof useCreateCoinRuleMutation>[0]
  update: ReturnType<typeof useUpdateCoinRuleMutation>[0]
}

function RuleForm({ centerId, scopes, rule, busy, create, update, onClose }: FormProps) {
  const { t } = useTranslation()
  const { control, register, handleSubmit, setError, clearErrors, formState } = useForm({
    defaultValues: { name: rule?.name ?? '', scope: rule?.scope ?? Object.keys(scopes)[0] ?? '', threshold: String(rule?.threshold ?? 90), coin: String(rule?.coin ?? 30) },
  })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const body = { name: v.name.trim(), scope: v.scope, threshold: Number(v.threshold), coin: Number(v.coin) }
    const res = await submitForm(
      () => (rule ? update({ centerId, id: rule.id, ...body }).unwrap() : create({ centerId, ...body }).unwrap()),
      err => applyServerErrors(err, setError, ['name', 'scope', 'threshold', 'coin']),
      t('common.saveError'),
    )
    if (!res) return
    toast.success(rule ? t('coinRules.form.saved') : t('coinRules.form.added'))
    onClose()
  })
  const reg = (k: 'name' | 'scope' | 'threshold' | 'coin') => ({ className: inputClass(e[k]), ...fieldAria(`crl-${k}`, e[k]?.message), ...register(k, { onChange: () => clearErrors(k) }) })
  const sel = (k: Parameters<typeof reg>[0]) => ({ control, name: k, onValueChange: () => clearErrors(k), ...fieldAria(`crl-${k}`, e[k]?.message) })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('coinRules.form.name')} htmlFor="crl-name" required error={e.name?.message}>
        <input placeholder={t('coinRules.form.namePlaceholder')} {...reg('name')} />
      </Field>
      <Field label={t('coinRules.form.scope')} htmlFor="crl-scope" required error={e.scope?.message}>
        <FormSelect {...sel('scope')}>
          {Object.entries(scopes).map(([value, label]) => (
            <option key={value} value={value}>
              {label}
            </option>
          ))}
        </FormSelect>
      </Field>
      <div className="grid grid-cols-2 gap-4">
        <Field label={t('coinRules.form.threshold')} htmlFor="crl-threshold" required error={e.threshold?.message}>
          <input type="number" inputMode="numeric" {...reg('threshold')} />
        </Field>
        <Field label={t('coinRules.form.coin')} htmlFor="crl-coin" required error={e.coin?.message}>
          <input type="number" inputMode="numeric" {...reg('coin')} />
        </Field>
      </div>
      <FormFooter busy={busy} onCancel={onClose} submit={rule ? t('coinRules.form.save') : t('coinRules.form.add')} />
    </form>
  )
}
