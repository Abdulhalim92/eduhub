/* «Баланс и счета» кабинета центра (CTR-STL-010): данные — GET /centers/{id}/finance (features/finance);
   здесь — оплата своего счёта онлайн. Пополняет баланс только платформа; касса и платежи учеников сюда не попадают (BR-022). */
import { baseApi, centerMoneyTags } from '@/api/baseApi'
import type { InvoiceDto } from '@/features/billing/api/types'

export const balanceApi = baseApi.injectEndpoints({
  endpoints: build => ({
    payInvoiceOnline: build.mutation<InvoiceDto, { centerId: number; id: string }>({
      query: ({ centerId, id }) => ({ url: `/centers/${centerId}/invoices/${encodeURIComponent(id)}/pay-online`, method: 'POST' }),
      invalidatesTags: (_r, _e, { centerId }) => [...centerMoneyTags(centerId), 'Cabinet', 'Courses'],
    }),
  }),
})

export const { usePayInvoiceOnlineMutation } = balanceApi
