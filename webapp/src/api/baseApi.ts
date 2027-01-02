/* Один createApi на всё приложение. Запросы экранов к нему добавляются в их собственных файлах
   (pages/<раздел>/api/<раздел>Api.ts → baseApi.injectEndpoints).

   Данные — с сервера «Линия» (backend/): VITE_API_URL, по умолчанию /api (Vite проксирует на :8080).
   Копия frontend/src/api/baseApi.ts: свои теги и заголовок Accept-Language; общего пакета у двух клиентов нет. */
import { createApi, fetchBaseQuery, type BaseQueryFn, type FetchArgs, type FetchBaseQueryError } from '@reduxjs/toolkit/query/react'
import i18n from '@/i18n'
import { clearSession, getRefreshToken, getToken, saveTokens } from '@/lib/session'
import type { ApiError } from './errors'

const NOT_IMPLEMENTED = 'Раздел ещё не подключён к серверу'
const NETWORK = 'Нет связи с сервером. Проверьте соединение и повторите.'

const baseUrl = () => new URL(import.meta.env.VITE_API_URL ?? '/api', window.location.origin).toString().replace(/\/?$/, '/')

const rawBaseQuery = fetchBaseQuery({
  baseUrl: '/', // настоящий адрес подставляется в baseQuery: window ещё может быть недоступен при импорте модуля
  prepareHeaders: headers => {
    // свой заголовок у запроса (токен выбора членства при входе по SMS-коду) не перезаписываем
    const token = getToken()
    if (token && !headers.has('Authorization')) headers.set('Authorization', `Bearer ${token}`)
    headers.set('Accept-Language', i18n.language)
    return headers
  },
})

function toApiError(error: FetchBaseQueryError): ApiError {
  const { status } = error
  const body = ('data' in error && typeof error.data === 'object' && error.data !== null ? error.data : {}) as Partial<ApiError>
  if (status === 'FETCH_ERROR' || status === 'TIMEOUT_ERROR') return { code: 'NETWORK', message: NETWORK, fields: {}, status: 0 }
  // ответ не JSON (например, «404 page not found» от gin) — смотрим на HTTP-статус
  const http = typeof status === 'number' ? status : 'originalStatus' in error ? error.originalStatus : 0
  if (typeof body.code === 'string' && typeof body.message === 'string') return { code: body.code, message: body.message, fields: body.fields ?? {}, status: http }
  if (http === 404) return { code: 'NOT_IMPLEMENTED', message: NOT_IMPLEMENTED, fields: {}, status: http }
  return { code: 'INTERNAL', message: 'Внутренняя ошибка сервера', fields: {}, status: http }
}

/** Один обмен refresh-токена на все запросы, получившие 401 одновременно. true — токены обновлены. */
let refreshing: Promise<boolean> | null = null
function refreshTokens(): Promise<boolean> {
  const refreshToken = getRefreshToken()
  if (!refreshToken) return Promise.resolve(false)
  refreshing ??= fetch(baseUrl() + 'auth/refresh', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ refreshToken }) })
    .then(async r => {
      if (!r.ok) return false
      const t = (await r.json()) as { token?: string; refreshToken?: string }
      if (!t.token) return false
      saveTokens(t.token, t.refreshToken)
      return true
    })
    .catch(() => false)
    .finally(() => {
      refreshing = null
    })
  return refreshing
}

/** keepSession — 401 этого запроса не про сессию (неверный код подтверждения): без обмена токенов, повтора и выхода. */
export type ApiExtraOptions = { keepSession?: boolean }

const baseQuery: BaseQueryFn<string | FetchArgs, unknown, ApiError, ApiExtraOptions> = async (args, api, extra) => {
  const req = typeof args === 'string' ? { url: args } : args
  const hadToken = !!getToken()
  const keepSession = extra?.keepSession === true
  const send = () => rawBaseQuery({ ...req, url: baseUrl() + req.url.replace(/^\//, '') }, api, {})
  let res = await send()
  // access-токен короткий: при 401 один раз меняем refresh-токен на новую пару и повторяем запрос
  if (res.error?.status === 401 && hadToken && !keepSession && (await refreshTokens())) res = await send()
  if (!res.error) return { data: res.data }
  const error = toApiError(res.error)
  // обновить не удалось — сессия закончилась: на вход
  if (error.code === 'UNAUTHORIZED' && hadToken && !keepSession) {
    clearSession()
    if (!window.location.pathname.startsWith('/login')) window.location.assign(`/login?next=${encodeURIComponent(window.location.pathname + window.location.search)}`)
  }
  return { error }
}

export const baseApi = createApi({
  reducerPath: 'api',
  baseQuery,
  tagTypes: [
    // ученик и родитель
    'Me',
    'Charges',
    'Transfers',
    'Points',
    'Finance',
    'Tests',
    'Children',
    'MyHomework',
    'Rewards',
    'RewardOrders',
    'Ratings',
    'Stories',
    'Achievements',
    'Profile',
    'ChildProfile',
    'Invites',
    // преподаватель
    'TeacherSchedule',
    'TeacherLesson',
    'TeacherGroup',
    'GroupMaterials',
    'PointBudget',
    'PointGrants',
    'TeacherStudent',
    'TeacherTests',
    'Homework',
    'Courses',
    'Salary',
    // общее
    'Chats',
  ],
  // данные экрана свежие 30 с: переход туда-обратно не дёргает сервер
  refetchOnMountOrArgChange: 30,
  endpoints: () => ({}),
})
