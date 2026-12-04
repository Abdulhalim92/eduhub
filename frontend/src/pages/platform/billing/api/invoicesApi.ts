/* Реестр счетов (PLT-BIL-050) и напоминания об оплате (PLT-BIL-060). Карточка счёта и операции со счётом —
   общие для нескольких экранов: features/billing/api/billingApi.ts. */
import { baseApi } from '@/api/baseApi'
import { toInvoice } from '@/features/billing/api/billingApi'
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
  }),
})

export const { useGetInvoicesQuery, useRemindInvoicesMutation } = invoicesApi
