/* Выбор языка интерфейса (SYS-I18-010): русский и таджикский. Сразу меняет язык и запоминает выбор на устройстве;
   onChange — ещё и сохранить выбор на сервере (профиль). */
import { useTranslation } from 'react-i18next'
import { LANGUAGES, setLanguage, type Language } from '@/i18n'
import { cn } from '@/lib/utils'

export function LanguageSwitch({ className, onChange }: { className?: string; onChange?: (lng: Language) => void }) {
  const { t, i18n } = useTranslation()
  return (
    <div role="radiogroup" aria-label={t('profile.language')} className={cn('inline-grid grid-cols-2 gap-1 rounded-xl bg-slate-100 p-1', className)}>
      {LANGUAGES.map((lng: Language) => {
        const active = i18n.language === lng
        return (
          <button
            key={lng}
            type="button"
            role="radio"
            aria-checked={active}
            lang={lng}
            onClick={() => {
              if (active) return
              setLanguage(lng)
              onChange?.(lng)
            }}
            className={cn(
              'min-h-9 rounded-lg px-3 text-xs font-semibold transition',
              active ? 'bg-white text-heading shadow-xs' : 'text-slate-500 hover:text-slate-700',
            )}
          >
            {t(`languages.${lng}`)}
          </button>
        )
      })}
    </div>
  )
}
