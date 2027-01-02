/* Поля настроек выдачи теста (BR-048): дата открытия, срок, число попыток и проходной балл. Общие для конструктора, выдачи теста
   курса и правки настроек. Ошибки сервера по полю передаются через serverError. */
import { useTranslation } from 'react-i18next'
import { Field } from '@/global/components/Field'
import { Select } from '@/global/components/Select'
import { fieldAria, inputClass } from '@/global/components/form-styles'
import { ATTEMPTS, type SettingsDraft, settingsProblem } from '../../lib/testSettings'

type Props = {
  idPrefix: string
  value: SettingsDraft
  onChange: (patch: Partial<SettingsDraft>) => void
  showProblems: boolean
  serverError?: { field: string; message: string } | null
}

export function SettingsFields({ idPrefix, value, onChange, showProblems, serverError }: Props) {
  const { t } = useTranslation()
  const problem = showProblems ? settingsProblem(value) : null
  const server = (field: string) => (serverError?.field === field ? serverError.message : undefined)
  const passError = problem === 'passPct' ? t('teacher.tests.settings.passPctError') : server('passPct')
  const deadlineError = problem === 'deadline' ? t('teacher.tests.settings.deadlineError') : server('deadline')
  const id = (f: string) => `${idPrefix}-${f}`

  return (
    <>
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label={t('teacher.tests.settings.opensAt')} htmlFor={id('opens')} optional hint={t('teacher.tests.settings.opensAtHint')} error={server('opensAt')}>
          <input {...fieldAria(id('opens'), server('opensAt'), true)} type="date" value={value.opensAt} onChange={e => onChange({ opensAt: e.target.value })} className={inputClass(server('opensAt'))} />
        </Field>
        <Field label={t('teacher.tests.deadline')} htmlFor={id('deadline')} optional hint={t('teacher.tests.deadlineHint')} error={deadlineError}>
          <input {...fieldAria(id('deadline'), deadlineError, true)} type="datetime-local" value={value.deadline} onChange={e => onChange({ deadline: e.target.value })} className={inputClass(deadlineError)} />
        </Field>
      </div>
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label={t('teacher.tests.settings.attempts')} htmlFor={id('attempts')} hint={t('teacher.tests.settings.attemptsHint')} error={server('maxAttempts')}>
          <Select id={id('attempts')} value={String(value.maxAttempts)} onChange={v => onChange({ maxAttempts: Number(v) })} size="md">
            {ATTEMPTS.map(n => (
              <option key={n} value={String(n)}>
                {n === 0 ? t('teacher.tests.settings.unlimited') : t('teacher.tests.settings.attemptsN', { count: n })}
              </option>
            ))}
          </Select>
        </Field>
        <Field label={t('teacher.tests.settings.passPct')} htmlFor={id('pass')} optional hint={t('teacher.tests.settings.passPctHint')} error={passError}>
          <input
            {...fieldAria(id('pass'), passError, true)}
            type="number"
            inputMode="numeric"
            min={1}
            max={100}
            value={value.passPct}
            placeholder="70"
            onChange={e => onChange({ passPct: e.target.value })}
            className={inputClass(passError)}
          />
        </Field>
      </div>
    </>
  )
}

