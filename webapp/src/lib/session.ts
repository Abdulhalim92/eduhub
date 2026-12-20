/* Сессия после входа: пользователь, активный центр и роль, токены сервера.
   Хранится в localStorage: приложение на телефоне открывают много раз в день, вход не должен теряться при закрытии вкладки
   (в отличие от кабинетов в frontend/, где сессия живёт до закрытия вкладки). На проде лучше httpOnly-cookie — это решение бэкенда. */
import type { Session } from '@/pages/auth/api/types'

const KEY = 'liniya.app.session'
const TOKEN = 'liniya.app.token'
const REFRESH = 'liniya.app.refresh'

const read = (key: string) => {
  try {
    return localStorage.getItem(key)
  } catch {
    return null
  }
}

export function saveSession(s: Session, token?: string | null, refreshToken?: string | null) {
  try {
    localStorage.setItem(KEY, JSON.stringify(s))
    saveTokens(token, refreshToken)
  } catch {
    /* без хранилища сессия не запомнится */
  }
}

/** Новая пара токенов после обмена refresh-токена (POST /auth/refresh). */
export function saveTokens(token?: string | null, refreshToken?: string | null) {
  try {
    if (token) localStorage.setItem(TOKEN, token)
    if (refreshToken) localStorage.setItem(REFRESH, refreshToken)
  } catch {
    /* без хранилища сессия не запомнится */
  }
}

export function getSession(): Session | null {
  try {
    return JSON.parse(read(KEY) ?? 'null')
  } catch {
    return null
  }
}

export const getToken = () => read(TOKEN)
export const getRefreshToken = () => read(REFRESH)

export function clearSession() {
  try {
    localStorage.removeItem(KEY)
    localStorage.removeItem(TOKEN)
    localStorage.removeItem(REFRESH)
  } catch {
    /* ignore */
  }
}
