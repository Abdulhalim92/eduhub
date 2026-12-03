/* «Касса»: смена, приём оплаты (касса, терминал, карта, перевод сотруднику), список платежей, сверка, возврат, настройки.
   Все проверки (смена, лимит скидки баллами, дубль номера p2p — BR-033) — на сервере. */
import { baseApi } from '@/api/baseApi'
import type { CashSettings, Payment, PaymentInput, Shift, ZReport } from './types'

/** Платёж меняет кассу, начисления, баллы и отчёт о прибыли. */
const afterPayment = ['Cash', 'Charges', 'CenterPeople', 'Profit'] as const

export const cashApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getPayments: build.query<Payment[], { centerId: number; status: string }>({
      query: ({ centerId, status }) => ({ url: `/centers/${centerId}/payments`, params: { status } }),
      transformResponse: (r: Payment[] | null) => r ?? [],
      providesTags: ['Cash'],
    }),
    createPayment: build.mutation<Payment, { centerId: number } & PaymentInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/payments`, method: 'POST', body }),
      invalidatesTags: [...afterPayment],
    }),
    refundPayment: build.mutation<Payment, { centerId: number; id: number; reason: string }>({
      query: ({ centerId, id, reason }) => ({ url: `/centers/${centerId}/payments/${id}/refund`, method: 'POST', body: { reason } }),
      invalidatesTags: [...afterPayment],
    }),
    /** selfConfirm — сверяет тот же человек, что принял платёж (BR-040). */
    reconcilePayment: build.mutation<Payment, { centerId: number; id: number; selfConfirm: boolean }>({
      query: ({ centerId, id, selfConfirm }) => ({ url: `/centers/${centerId}/payments/${id}/reconcile`, method: 'POST', body: { selfConfirm } }),
      invalidatesTags: ['Cash', 'Profit'],
    }),
    getShift: build.query<Shift, { centerId: number; id: number }>({
      query: ({ centerId, id }) => `/centers/${centerId}/cash/shifts/${id}`,
      transformResponse: (r: Shift | { shift: Shift }) => ('shift' in r ? r.shift : r),
      providesTags: ['Cash'],
    }),
    openShift: build.mutation<Shift, { centerId: number; cashierName: string }>({
      query: ({ centerId, cashierName }) => ({ url: `/centers/${centerId}/cash/shifts`, method: 'POST', body: { cashierName } }),
      invalidatesTags: ['Cash'],
    }),
    closeShift: build.mutation<ZReport, { centerId: number; id: number; countedCash: number | null }>({
      query: ({ centerId, id, countedCash }) => ({ url: `/centers/${centerId}/cash/shifts/${id}/close`, method: 'POST', body: { countedCash } }),
      invalidatesTags: ['Cash'],
    }),
    getCashSettings: build.query<CashSettings, number>({
      query: centerId => `/centers/${centerId}/cash/settings`,
      providesTags: ['CashSettings'],
    }),
    updateCashSettings: build.mutation<CashSettings, { centerId: number } & CashSettings>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/cash/settings`, method: 'PUT', body }),
      invalidatesTags: ['CashSettings'],
    }),
  }),
})

export const {
  useGetPaymentsQuery,
  useCreatePaymentMutation,
  useRefundPaymentMutation,
  useReconcilePaymentMutation,
  useGetShiftQuery,
  useOpenShiftMutation,
  useCloseShiftMutation,
  useGetCashSettingsQuery,
  useUpdateCashSettingsMutation,
} = cashApi
