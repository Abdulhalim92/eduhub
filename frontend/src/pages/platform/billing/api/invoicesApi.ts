/* Реестр счетов (PLT-BIL-050), напоминания об оплате (PLT-BIL-060) и запросы центров на пополнение баланса (CTR-STL-010, Q-018).
   Карточка счёта и операции со счётом — общие для нескольких экранов: features/billing/api/billingApi.ts. */
import { baseApi } from '@/api/baseApi'
import { toInvoice } from '@/features/billing/api/billingApi'
import type { TopUpRequestDto } from '@/features/finance/api/types'
import type { InvoicesListResponse, InvoicesPage, InvoicesQuery, RemindResult } from './types'

export const invoicesApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getInvoices: build.query<InvoicesPage, InvoicesQuery>({
      query: params => ({ url: '/billing/invoices', params }),
      transformResponse: (r: InvoicesListResponse): InvoicesPage => ({ items: r.items.map(toInvoice), summary: r.meta }),
      providesTags: ['Invoice'],
    }),
    remindInvoices: build.mutation<RemindResult, string[]>({
      query: ids => ({ url: '/billing/invoices/remind', method: 'POST', body: { ids } }),
      invalidatesTags: ['Invoice'],
    }),
    getTopUpRequests: build.query<TopUpRequestDto[], 'pending' | 'resolved' | ''>({
      query: status => ({ url: '/billing/topup-requests', params: status ? { status } : undefined }),
      providesTags: ['TopUpRequests'],
    }),
    /** Закрыть запрос после фактического пополнения (PLT-BAL-030); само пополнение — отдельной операцией. */
    resolveTopUpRequest: build.mutation<TopUpRequestDto, { id: number; centerId: number }>({
      query: ({ id }) => ({ url: `/billing/topup-requests/${id}/resolve`, method: 'POST' }),
      invalidatesTags: (_r, _e, { centerId }) => ['TopUpRequests', { type: 'Finance', id: centerId }],
    }),
  }),
})

export const { useGetInvoicesQuery, useRemindInvoicesMutation, useGetTopUpRequestsQuery, useResolveTopUpRequestMutation } = invoicesApi
