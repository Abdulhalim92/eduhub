/* «Заявки на подключение» (PLT-CTR-070): очередь заявок центров, одобрение (центр создаётся как в PLT-CTR-020) и отклонение с причиной.
   Проверки (название свободно, логин, заявка ещё не обработана) — на сервере. */
import { baseApi, centerListTags } from '@/api/baseApi'
import type { ApproveInput, ApproveResult, ConnectRequestsList, ConnectRequestsQuery } from './types'

export const requestsApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getConnectRequests: build.query<ConnectRequestsList, ConnectRequestsQuery>({
      query: params => ({ url: '/signup/connect-requests', params }),
      providesTags: ['ConnectRequests'],
    }),
    approveConnectRequest: build.mutation<ApproveResult, { id: number } & ApproveInput>({
      query: ({ id, ...body }) => ({ url: `/signup/connect-requests/${id}/approve`, method: 'POST', body }),
      invalidatesTags: ['ConnectRequests', ...centerListTags, 'CabinetCenters'],
    }),
    declineConnectRequest: build.mutation<{ ok: boolean }, { id: number; reason: string }>({
      query: ({ id, reason }) => ({ url: `/signup/connect-requests/${id}/decline`, method: 'POST', body: { reason } }),
      invalidatesTags: ['ConnectRequests'],
    }),
  }),
})

export const { useGetConnectRequestsQuery, useApproveConnectRequestMutation, useDeclineConnectRequestMutation } = requestsApi
