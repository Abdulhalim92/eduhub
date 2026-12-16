/* Настройки кассы и баллов (CTR-SET-010): курс балла, максимальная скидка баллами, срок жизни баллов, порог крупного сторно. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useGetCashSettingsQuery, useUpdateCashSettingsMutation } from '../api/cashApi'
import type { CashSettings } from '../api/types'

const KEYS = ['coinRate', 'maxDiscountPct', 'coinTtlDays', 'largeReversalSomoni'] as const

export function SettingsDialog({ open, centerId, onClose }: { open: boolean; centerId: number; onClose: () => void }) {
  const { t } = useTranslation()
  const settings = useGetCashSettingsQuery(centerId, { skip: !open }).data
  const [update, { isLoading }] = useUpdateCashSettingsMutation()
  return (
    <FormDialog open={open} busy={isLoading} onClose={onClose} title={t('cash.settings.title')} text={t('cash.settings.text')}>
      {open && settings && <SettingsForm settings={settings} centerId={centerId} busy={isLoading} update={update} onClose={onClose} />}
    </FormDialog>
  )
}

function SettingsForm({ settings, centerId, busy, update, onClose }: { settings: CashSettings; centerId: number; busy: boolean; update: ReturnType<typeof useUpdateCashSettingsMutation>[0]; onClose: () => void }) {
  const { t } = useTranslation()
  const { register, handleSubmit, setError, clearErrors, formState } = useForm({ defaultValues: Object.fromEntries(KEYS.map(k => [k, String(settings[k])])) as Record<(typeof KEYS)[number], string> })
  const e = formState.errors
  const onSubmit = handleSubmit(async v => {
    const body = Object.fromEntries(KEYS.map(k => [k, Number(v[k])])) as unknown as CashSettings
    const res = await submitForm(() => update({ centerId, ...body }).unwrap(), err => applyServerErrors(err, setError, [...KEYS]), t('common.saveError'))
    if (!res) return
    toast.success(t('cash.settings.saved'))
    onClose()
  })
  return (
    <form onSubmit={onSubmit} noValidate className="flex flex-col gap-4">
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        {KEYS.map(k => (
          <Field key={k} label={t(`cash.settings.${k}`)} htmlFor={`cs-${k}`} hint={t(`cash.settings.${k}Hint`)} error={e[k]?.message}>
            <input type="number" inputMode="numeric" className={inputClass(e[k])} {...fieldAria(`cs-${k}`, e[k]?.message, true)} {...register(k, { onChange: () => clearErrors(k) })} />
          </Field>
        ))}
      </div>
      <FormFooter busy={busy} onCancel={onClose} submit={t('common.save')} />
    </form>
  )
}
