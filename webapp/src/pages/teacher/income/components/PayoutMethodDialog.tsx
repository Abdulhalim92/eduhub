/* Смена способа получения: карта, кошелёк, банковский перевод или наличные в центре. Реквизиты вводятся заново каждый раз:
   сервер хранит их зашифрованными и отдаёт только маску, поэтому поле не заполняется прежним значением (BR-054). */
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { ChoiceCard } from '@/global/components/ChoiceCard'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { submitForm } from '@/lib/submit-form'
import { useSetPayoutMethodMutation } from '../../api/teacherApi'
import type { PayoutMethod, PayoutMethodKind } from '../../api/types'

const KINDS: PayoutMethodKind[] = ['card', 'wallet', 'bank', 'cash']

export function PayoutMethodDialog({ current, onClose }: { current: PayoutMethod; onClose: () => void }) {
  const { t } = useTranslation()
  const [save, { isLoading }] = useSetPayoutMethodMutation()
  const [method, setMethod] = useState<PayoutMethodKind>(current.method || 'card')
  const [requisites, setRequisites] = useState('')
  const [errors, setErrors] = useState<Record<string, string>>({})
  const needsRequisites = method !== 'cash'

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    setErrors({})
    const value = requisites.trim()
    if (needsRequisites && value.replace(/\s/g, '').length < 4) {
      setErrors({ requisites: t('teacher.income.method.requisitesShort') })
      return
    }
    const ok = await submitForm(
      () => save({ method, requisites: needsRequisites ? value : '' }).unwrap(),
      err => {
        if (!isApiError(err) || Object.keys(err.fields).length === 0) return false
        setErrors(Object.fromEntries(Object.keys(err.fields).map(k => [k, err.message])))
        return true
      },
      t('teacher.income.method.saveError'),
    )
    if (ok) {
      setRequisites('')
      toast.success(t('teacher.income.method.saved'))
      onClose()
    }
  }

  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={t('teacher.income.method.title')} text={t('teacher.income.method.dialogText')}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <div role="radiogroup" aria-label={t('teacher.income.method.title')} className="grid gap-2 sm:grid-cols-2">
          {KINDS.map(k => (
            <ChoiceCard key={k} checked={method === k} onSelect={() => setMethod(k)} title={t(`teacher.income.method.kinds.${k}`)} />
          ))}
        </div>
        {errors.method && <p className="text-xs text-rose-600">{errors.method}</p>}
        {needsRequisites && (
          <Field label={t(`teacher.income.method.requisites.${method}`)} htmlFor="payout-requisites" required hint={t('teacher.income.method.requisitesHint')} error={errors.requisites}>
            <input
              {...fieldAria('payout-requisites', errors.requisites, true)}
              value={requisites}
              onChange={e => setRequisites(e.target.value)}
              autoComplete="off"
              spellCheck={false}
              maxLength={64}
              inputMode={method === 'bank' ? 'text' : 'numeric'}
              className={inputClass(errors.requisites)}
            />
          </Field>
        )}
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('teacher.income.method.save')} />
      </form>
    </FormDialog>
  )
}
