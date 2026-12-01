/* Сессия после входа: пользователь и токен доступа сервера — в sessionStorage (живёт до закрытия вкладки).
   Сервер выдаёт токен в теле ответа (backend/internal/auth); на проде лучше httpOnly-cookie — это решение бэкенда, тогда модуль упростится. */
import type { Session } from '@/pages/auth/api/types'

const KEY = 'liniya.session'
const TOKEN = 'liniya.token'
const REFRESH = 'liniya.refresh'

const read = (key: string) => {
  try {
    return sessionStorage.getItem(key)
  } catch {
    return null
  }
}

export function saveSession(s: Session, token?: string | null, refreshToken?: string | null) {
  try {
    sessionStorage.setItem(KEY, JSON.stringify({ login: s.login, role: s.role, name: s.name, centerId: s.centerId }))
    saveTokens(token, refreshToken)
  } catch {
    /* без хранилища сессия не запомнится */
  }
}

/** Новая пара токенов после обмена refresh-токена (POST /auth/refresh). */
export function saveTokens(token?: string | null, refreshToken?: string | null) {
  try {
    if (token) sessionStorage.setItem(TOKEN, token)
    if (refreshToken) sessionStorage.setItem(REFRESH, refreshToken)
  } catch {
    /* без хранилища сессия не запомнится */
  }
}

/** Кто вошёл: имя и роль для карточки пользователя в сайдбаре. */
export function getSession(): Pick<Session, 'login' | 'role' | 'name' | 'centerId'> | null {
  try {
    return JSON.parse(read(KEY) ?? 'null')
  } catch {
    return null
  }
}

export function getToken(): string | null {
  return read(TOKEN)
}

export function getRefreshToken(): string | null {
  return read(REFRESH)
}

export function clearSession() {
  try {
    sessionStorage.removeItem(KEY)
    sessionStorage.removeItem(TOKEN)
    sessionStorage.removeItem(REFRESH)
  } catch {
    /* ignore */
  }
}
