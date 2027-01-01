/* Имя в профиле: 1–100 знаков; «Сохранить» активна, когда имя изменено. Ошибку поля сервера (displayName) — под полем. */
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { NAME_MAX } from '../lib/photo'

type Form = { displayName: string }

export function NameForm({ id, label, value, hint, onSave }: { id: string; label: string; value: string; hint?: string; onSave: (name: string) => Promise<unknown> }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, control, formState, reset } = useForm<Form>({ values: { displayName: value } })
  const err = formState.errors.displayName?.message
  const next = (useWatch({ control, name: 'displayName' }) ?? '').trim()

  const onSubmit = handleSubmit(async f => {
    const name = f.displayName.trim()
    if (!name || [...name].length > NAME_MAX) return setError('displayName', { message: t('profile.nameError', { max: NAME_MAX }) }, { shouldFocus: true })
    const ok = await submitForm(() => onSave(name), e => applyServerErrors(e, setError, ['displayName']), t('common.saveError'))
    if (ok === undefined) return
    reset({ displayName: name })
    toast.success(t('profile.nameSaved'))
  })

  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-2 sm:flex-row sm:items-start">
      <div className="flex-1">
        <Field label={label} htmlFor={id} hint={hint} error={err}>
          <input {...register('displayName')} {...fieldAria(id, err, !!hint)} maxLength={NAME_MAX} autoComplete="name" className={inputClass(err)} />
        </Field>
      </div>
      <Button type="submit" size="lg" className="sm:mt-6" disabled={formState.isSubmitting || next === value.trim()}>
        {formState.isSubmitting ? t('common.saving') : t('common.save')}
      </Button>
    </form>
  )
}
