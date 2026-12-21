/* i18next: языки интерфейса — русский и таджикский (SYS-I18-010). Выбор языка запоминается на устройстве и уходит серверу
   в Accept-Language, чтобы сообщения об ошибках приходили на том же языке. */
import i18n from 'i18next'
import { initReactI18next } from 'react-i18next'
import { ru } from './locales/ru'
import { tg } from './locales/tg'

export const defaultNS = 'translation'
export const resources = { ru: { translation: ru }, tg: { translation: tg } } as const
export const LANGUAGES = ['ru', 'tg'] as const
export type Language = (typeof LANGUAGES)[number]

const KEY = 'liniya.lang'

const isLanguage = (v: unknown): v is Language => typeof v === 'string' && (LANGUAGES as readonly string[]).includes(v)

function storedLanguage(): Language {
  try {
    const v = localStorage.getItem(KEY)
    return isLanguage(v) ? v : 'ru'
  } catch {
    return 'ru'
  }
}

i18n.use(initReactI18next).init({
  lng: storedLanguage(),
  fallbackLng: 'ru',
  resources,
  defaultNS,
  initAsync: false, // ресурсы встроены — переводы доступны сразу, без мигания ключей
  interpolation: { escapeValue: false }, // React сам экранирует вывод
})

document.documentElement.lang = i18n.language

export const currentLanguage = (): Language => (isLanguage(i18n.language) ? i18n.language : 'ru')

export function setLanguage(lng: Language) {
  try {
    localStorage.setItem(KEY, lng)
  } catch {
    /* без хранилища язык не запомнится, но сменится сейчас */
  }
  document.documentElement.lang = lng
  void i18n.changeLanguage(lng)
}

export default i18n
