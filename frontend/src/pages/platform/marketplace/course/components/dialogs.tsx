/* Диалоги страницы курса платформы: причина (отзыв доступа, отказ по заявке), передача курса центру. */
import { useForm, useWatch } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import type { Course } from '@/features/course/api/types'
import { useGetCentersQuery } from '@/pages/platform/centers/api/centersApi'
import { FormSelect } from '@/global/components/Select'

/** Каркас диалога и отправка формы — общие (components/FormDialog, lib/submit-form). */
const Shell = FormDialog
const Footer = FormFooter
/** Выполнить запрос; ошибки полей — под полями, остальные — тостом. true — успех. */
const run = async (save: () => Promise<unknown>, onFieldErrors: (e: unknown) => boolean, fallback: string) => (await submitForm(save, onFieldErrors, fallback)) !== undefined

export function ReasonDialog({
  open,
  title,
  text,
  submit,
  busy,
  onClose,
  onSave,
}: {
  open: boolean
  title: string
  text: string
  submit: string
  busy: boolean
  onClose: () => void
  onSave: (reason: string) => Promise<unknown>
}) {
  return (
    <Shell open={open} busy={busy} onClose={onClose} title={title} text={text}>
      {open && <ReasonForm key={title} submit={submit} busy={busy} onClose={onClose} onSave={onSave} />}
    </Shell>
  )
}

function ReasonForm({ submit, busy, onClose, onSave }: { submit: string; busy: boolean; onClose: () => void; onSave: (reason: string) => Promise<unknown> }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: { reason: '' } })
  const error = formState.errors.reason?.message
  const onSubmit = handleSubmit(async v => {
    if (await run(() => onSave(v.reason.trim()), e => applyServerErrors(e, setError, ['reason']), t('common.saveError'))) onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('course.reason')} htmlFor="course-reason" required error={error}>
        <textarea rows={2} autoFocus className={inputClass(error)} {...fieldAria('course-reason', error)} {...register('reason', { onChange: () => clearErrors('reason') })} />
      </Field>
      <Footer busy={busy} onCancel={onClose} submit={submit} />
    </form>
  )
}

/** Передать курс центру без заявки: счётом, списанием с баланса или бесплатно по причине (PLT-MKT-080). */
export function GrantDialog({
  course,
  open,
  busy,
  onClose,
  onSave,
}: {
  course: Course
  open: boolean
  busy: boolean
  onClose: () => void
  onSave: (v: { centerId: number; mode: 'invoice' | 'balance' | 'bonus'; reason: string }) => Promise<unknown>
}) {
  const { t } = useTranslation()
  return (
    <Shell open={open} busy={busy} onClose={onClose} title={t('course.grant.title', { title: course.title })} text={t('course.grant.text')}>
      {open && <GrantForm busy={busy} onClose={onClose} onSave={onSave} />}
    </Shell>
  )
}

function GrantForm({ busy, onClose, onSave }: { busy: boolean; onClose: () => void; onSave: (v: { centerId: number; mode: 'invoice' | 'balance' | 'bonus'; reason: string }) => Promise<unknown> }) {
  const { t } = useTranslation()
  const centers = (useGetCentersQuery({ page: 1, pageSize: 100 }).data?.items ?? []).filter(c => c.status === 'active')
  const { register, handleSubmit, control, setError, clearErrors, formState } = useForm({ defaultValues: { centerId: '', mode: 'invoice', reason: '' } })
  const errors = formState.errors
  const mode = useWatch({ control, name: 'mode' }) as 'invoice' | 'balance' | 'bonus'
  const onSubmit = handleSubmit(async v => {
    if (!v.centerId) return setError('centerId', { message: t('course.grant.pickCenter') })
    const ok = await run(() => onSave({ centerId: Number(v.centerId), mode, reason: v.reason.trim() }), e => applyServerErrors(e, setError, ['centerId', 'reason']), t('common.saveError'))
    if (ok) onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <Field label={t('course.grant.center')} htmlFor="grant-center" required error={errors.centerId?.message}>
        <FormSelect control={control} name="centerId" {...fieldAria('grant-center', errors.centerId?.message)} onValueChange={() => clearErrors('centerId')}>
          <option value="">{t('course.grant.pickCenter')}</option>
          {centers.map(c => (
            <option key={c.id} value={c.id}>
              {c.name} · {c.city}
            </option>
          ))}
        </FormSelect>
      </Field>
      <fieldset className="flex flex-col gap-2">
        <legend className="mb-1 text-[11px] font-semibold text-slate-600">{t('course.grant.mode')}</legend>
        {(['invoice', 'balance', 'bonus'] as const).map(m => (
          <label key={m} className="flex cursor-pointer items-start gap-2.5 rounded-xl border border-slate-200 p-3 text-xs has-checked:border-brand has-checked:bg-brand-light/40">
            <input type="radio" value={m} className="mt-0.5 accent-brand" {...register('mode')} />
            <span>
              <span className="block font-semibold text-heading">{t(`course.grant.modes.${m}`)}</span>
              <span className="text-[11px] text-slate-500">{t(`course.grant.modesHint.${m}`)}</span>
            </span>
          </label>
        ))}
      </fieldset>
      {mode === 'bonus' && (
        <Field label={t('course.reason')} htmlFor="grant-reason" required error={errors.reason?.message}>
          <textarea rows={2} className={inputClass(errors.reason)} {...fieldAria('grant-reason', errors.reason?.message)} {...register('reason', { onChange: () => clearErrors('reason') })} />
        </Field>
      )}
      <Footer busy={busy} onCancel={onClose} submit={t('course.grant.submit')} />
    </form>
  )
}

