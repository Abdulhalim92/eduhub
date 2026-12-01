/* Блокировка и разблокировка центра платформой (PLT-CTR, BR-012): причина обязательна, запись в журнал аудита.
   Заблокированному центру недоступны вход в режим поддержки, смена тарифа, покупки, заявки и начисления — правила на сервере. */
import { baseApi, centerMoneyTags } from '@/api/baseApi'
import type { CenterDto, CenterStatus } from './types'

export const centerStatusApi = baseApi.injectEndpoints({
  endpoints: build => ({
    setCenterStatus: build.mutation<CenterDto, { centerId: number; status: CenterStatus; reason: string }>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/status`, method: 'POST', body }),
      invalidatesTags: (_r, _e, { centerId }) => [...centerMoneyTags(centerId), 'Cabinet'],
    }),
  }),
})

export const { useSetCenterStatusMutation } = centerStatusApi
