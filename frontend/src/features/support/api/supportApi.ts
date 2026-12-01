/* Вход SuperAdmin в кабинет центра (PLT-CTR-050): с причиной, без записи в журнале аудита вход не выполняется (NFR-SEC-030).
   Сессия поддержки живёт 30 минут. Заблокированному центру вход недоступен (BR-012) — проверяет сервер. */
import { baseApi } from '@/api/baseApi'

export interface SupportSession {
  ok: boolean
  centerId: number
  center: string
  expiresAt: string
}

export const supportApi = baseApi.injectEndpoints({
  endpoints: build => ({
    enterSupport: build.mutation<SupportSession, { centerId: number; reason: string }>({
      query: body => ({ url: '/support/sessions', method: 'POST', body }),
    }),
  }),
})

export const { useEnterSupportMutation } = supportApi
