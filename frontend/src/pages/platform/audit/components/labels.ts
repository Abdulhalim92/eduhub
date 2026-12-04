/* Подписи кодов журнала: действие и поле «Было → Стало». Тексты — в i18n (audit.actions, audit.fields);
   точки в кодах заменяются на «_», неизвестный код показывается как есть. */
import type { TFunction } from 'i18next'

const key = (code: string) => code.replace(/\./g, '_')

export function actionLabel(t: TFunction, code: string): string {
  const labels = t('audit.actions', { returnObjects: true }) as Record<string, string>
  return labels[key(code)] ?? code
}

export function fieldLabel(t: TFunction, path: string): string {
  const labels = t('audit.fields', { returnObjects: true }) as Record<string, string>
  return labels[key(path)] ?? path
}
