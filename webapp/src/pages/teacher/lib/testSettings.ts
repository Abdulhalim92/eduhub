/* Настройки выдачи теста группе (BR-048): дата открытия по Душанбе, число попыток, проходной балл и срок. Проверки здесь —
   подсказки до отправки; правило проверяет сервер. */
import { useTranslation } from 'react-i18next'
import type { TestSettings } from '../api/types'
import { deadlineISO } from './testDraft'

/** Допустимые попытки; 0 — без ограничений. */
export const ATTEMPTS = [1, 2, 3, 5, 0] as const

export type SettingsDraft = {
  /** YYYY-MM-DD, '' — сразу. */
  opensAt: string
  maxAttempts: number
  /** Строка поля ввода, '' — без проходного балла. */
  passPct: string
  /** datetime-local по Душанбе, '' — без срока. */
  deadline: string
}

export const newSettings = (): SettingsDraft => ({ opensAt: '', maxAttempts: 1, passPct: '', deadline: '' })

/** ISO-момент → значение datetime-local по Душанбе (UTC+5). */
export const deadlineLocal = (iso: string | null) => (iso ? new Date(Date.parse(iso) + 5 * 3600_000).toISOString().slice(0, 16) : '')

export const settingsFromTest = (t: TestSettings & { deadline: string | null }): SettingsDraft => ({
  opensAt: t.opensAt ?? '',
  maxAttempts: t.maxAttempts,
  passPct: t.passPct === null ? '' : String(t.passPct),
  deadline: deadlineLocal(t.deadline),
})

export type SettingsProblem = 'passPct' | 'deadline'

export function settingsProblem(s: SettingsDraft): SettingsProblem | null {
  if (s.passPct !== '') {
    const n = Number(s.passPct)
    if (!Number.isInteger(n) || n < 1 || n > 100) return 'passPct'
  }
  // срок раньше даты открытия: тест закроется, не открывшись
  if (s.opensAt && s.deadline && s.deadline.slice(0, 10) < s.opensAt) return 'deadline'
  return null
}

export const toSettings = (s: SettingsDraft): TestSettings & { deadline: string | null } => ({
  opensAt: s.opensAt || null,
  maxAttempts: s.maxAttempts,
  passPct: s.passPct === '' ? null : Number(s.passPct),
  deadline: deadlineISO(s.deadline),
})

/** Краткая строка настроек для списка и карточки теста: «2 попытки · проходной 70% · откроется 10.03». */
export function useSettingsSummary() {
  const { t } = useTranslation()
  return (x: { maxAttempts: number; passPct: number | null; drawCount?: number | null }) =>
    [
      x.maxAttempts === 0 ? t('teacher.tests.settings.unlimited') : t('teacher.tests.settings.attemptsN', { count: x.maxAttempts }),
      x.passPct !== null && t('teacher.tests.settings.passShort', { pct: x.passPct }),
      x.drawCount && t('teacher.tests.settings.drawShort', { count: x.drawCount }),
    ]
      .filter(Boolean)
      .join(' · ')
}
