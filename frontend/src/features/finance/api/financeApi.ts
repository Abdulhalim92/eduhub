/* «Финансы центра» (PLT-BAL): баланс на платформе, журнал операций, открытые счета, пополнение и сторно ошибочного пополнения.
   Овердрафт отключён (Q-002): лимит не меняется. */
import { baseApi, centerMoneyTags } from '@/api/baseApi'
import type { CenterDto } from '@/features/centers/api/types'
import type { CenterFinance, TopUpPayload } from './types'

export const financeApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getFinance: build.query<CenterFinance, number>({
      query: centerId => `/centers/${centerId}/finance`,
      providesTags: (_r, _e, centerId) => [{ type: 'Finance', id: centerId }],
    }),
    /** Деньги уже поступили вне системы; основания проверяет сервер (BR-002). */
    topUp: build.mutation<CenterDto, { centerId: number; payload: TopUpPayload }>({
      query: ({ centerId, payload }) => ({ url: `/centers/${centerId}/balance/top-up`, method: 'POST', body: payload }),
      invalidatesTags: (_r, _e, { centerId }) => [...centerMoneyTags(centerId)],
    }),
    /** Сторно ошибочного пополнения (PLT-BAL-030, BR-010): причина обязательна, исходная запись остаётся в журнале. */
    reverseTopUp: build.mutation<CenterDto, { centerId: number; entryId: number; reason: string }>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/balance/reverse`, method: 'POST', body }),
      invalidatesTags: (_r, _e, { centerId }) => [...centerMoneyTags(centerId)],
    }),
  }),
})

export const { useGetFinanceQuery, useTopUpMutation, useReverseTopUpMutation } = financeApi
