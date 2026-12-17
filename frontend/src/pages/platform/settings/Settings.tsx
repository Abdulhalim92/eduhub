/* «Настройки платформы» (Q-040): список настроек со значением и значением по умолчанию; изменение — по одной, с записью в журнал. */
import { useForm } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Field } from '@/global/components/Field'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Button } from '@/components/ui/button'
import { applyServerErrors } from '@/lib/server-errors'
import { submitForm } from '@/lib/submit-form'
import { useGetSettingsQuery, useSetSettingMutation, type PlatformSetting } from './api/settingsApi'

export function Settings() {
  const { t } = useTranslation()
  const { data, error, refetch } = useGetSettingsQuery()
  return (
    <Page title={t('platformSettings.title')} subtitle={t('platformSettings.subtitle')}>
      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !data ? (
        <div className="h-40 animate-pulse rounded-2xl bg-slate-100" aria-busy />
      ) : data.length === 0 ? (
        <Panel className="py-14 text-center text-xs text-slate-500">{t('platformSettings.empty')}</Panel>
      ) : (
        <div className="flex max-w-2xl flex-col gap-4">
          {data.map(s => (
            <SettingRow key={s.key} s={s} />
          ))}
        </div>
      )}
    </Page>
  )
}

function SettingRow({ s }: { s: PlatformSetting }) {
  const { t } = useTranslation()
  const [save, { isLoading }] = useSetSettingMutation()
  const { register, handleSubmit, setError, clearErrors, formState, reset } = useForm({ values: { value: s.value } })
  const error = formState.errors.value?.message
  const id = `set-${s.key}`
  const onSubmit = handleSubmit(async v => {
    const res = await submitForm(() => save({ key: s.key, value: v.value.trim() }).unwrap(), e => applyServerErrors(e, setError, ['value']), t('common.saveError'))
    if (!res) return
    toast.success(t('platformSettings.saved', { label: s.label }))
    reset({ value: res.value })
  })
  return (
    <Panel className="p-5" aria-label={s.label}>
      <form onSubmit={onSubmit} noValidate className="flex flex-wrap items-end gap-3">
        <Field label={s.label} htmlFor={id} hint={t('platformSettings.default', { value: s.default, key: s.key })} error={error} className="min-w-56 flex-1">
          <input className={inputClass(error)} {...fieldAria(id, error, true)} {...register('value', { onChange: () => clearErrors('value') })} />
        </Field>
        <Button type="submit" size="lg" disabled={isLoading || !formState.isDirty}>
          {isLoading ? t('common.saving') : t('common.save')}
        </Button>
      </form>
    </Panel>
  )
}
