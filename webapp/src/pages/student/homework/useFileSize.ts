/* Размер файла подписью: «73 КБ», «1.2 МБ» (единицы — из строк перевода). */
import { useTranslation } from 'react-i18next'

export function useFileSize() {
  const { t } = useTranslation()
  return (bytes: number) =>
    bytes >= 1 << 20 ? t('homework.form.mb', { n: (bytes / (1 << 20)).toFixed(1) }) : t('homework.form.kb', { n: Math.max(1, Math.round(bytes / 1024)) })
}
