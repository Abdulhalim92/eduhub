/* «Баланс и счета» кабинета центра (CTR-STL-010): баланс, открытые счета и запросы пополнения — GET /centers/{id}/settlement;
   оплата своего счёта онлайн или с баланса, запрос на пополнение. Пополняет баланс только платформа (PLT-BAL-030);
   касса и платежи учеников сюда не попадают (BR-022). */
import { baseApi, centerMoneyTags } from '@/api/baseApi'
import type { InvoiceDto } from '@/features/billing/api/types'
import type { TopUpRequestDto } from '@/features/finance/api/types'
import type { Settlement } from './types'

/** После оплаты счёта устаревает всё, где видны деньги и тариф центра, а также курсы (купленная методика). */
const afterPay = (_r: unknown, _e: unknown, { centerId }: { centerId: number }) => [...centerMoneyTags(centerId), 'Cabinet' as const, 'Courses' as const]

export const balanceApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getSettlement: build.query<Settlement, number>({
      query: centerId => `/centers/${centerId}/settlement`,
      providesTags: (_r, _e, centerId) => [{ type: 'Finance', id: centerId }, 'TopUpRequests'],
    }),
    payInvoiceOnline: build.mutation<InvoiceDto, { centerId: number; id: string }>({
      query: ({ centerId, id }) => ({ url: `/centers/${centerId}/invoices/${encodeURIComponent(id)}/pay-online`, method: 'POST' }),
      invalidatesTags: afterPay,
    }),
    /** Списание ниже нуля запрещено (CTR-STL-010, критерий 6) — проверяет сервер. */
    payInvoiceFromBalance: build.mutation<InvoiceDto, { centerId: number; id: string }>({
      query: ({ centerId, id }) => ({ url: `/centers/${centerId}/invoices/${encodeURIComponent(id)}/pay-from-balance`, method: 'POST' }),
      invalidatesTags: afterPay,
    }),
    requestTopUp: build.mutation<TopUpRequestDto, { centerId: number; amount: number | null; note: string }>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/topup-request`, method: 'POST', body }),
      invalidatesTags: (_r, _e, { centerId }) => [{ type: 'Finance', id: centerId }, 'TopUpRequests'],
    }),
  }),
})

export const { useGetSettlementQuery, usePayInvoiceOnlineMutation, usePayInvoiceFromBalanceMutation, useRequestTopUpMutation } = balanceApi
