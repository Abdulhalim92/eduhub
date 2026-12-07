/* Интеграции центра (SMS, Telegram, push, эквайринг): включение и выключение платформой — GET/PUT /centers/{id}/integrations.
   Ответ — словарь «вид → включено». Действие записывается в журнал аудита на сервере. */
import { baseApi } from '@/api/baseApi'

export const INTEGRATION_KINDS = ['sms', 'telegram', 'push', 'acquiring'] as const
export type IntegrationKind = (typeof INTEGRATION_KINDS)[number]
export type Integrations = Record<IntegrationKind, boolean>

export const integrationsApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getIntegrations: build.query<Integrations, number>({
      query: centerId => `/centers/${centerId}/integrations`,
      providesTags: (_r, _e, centerId) => [{ type: 'Integrations', id: centerId }],
    }),
    setIntegration: build.mutation<Integrations, { centerId: number; kind: IntegrationKind; enabled: boolean }>({
      query: ({ centerId, kind, enabled }) => ({ url: `/centers/${centerId}/integrations/${kind}`, method: 'PUT', body: { enabled } }),
      // ответ — уже новое состояние: кладём его в кеш, без повторного запроса
      async onQueryStarted({ centerId }, { dispatch, queryFulfilled }) {
        const { data } = await queryFulfilled.catch(() => ({ data: undefined }))
        if (data) dispatch(integrationsApi.util.upsertQueryData('getIntegrations', centerId, data))
      },
    }),
  }),
})

export const { useGetIntegrationsQuery, useSetIntegrationMutation } = integrationsApi
