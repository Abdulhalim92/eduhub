/* «Начисления»: список за месяц, начисление вручную, ежемесячное начисление по ценам групп, исправление с причиной,
   оплата месяца баллами (CTR-FIN-030), перенос долга при переводе в другую группу (CTR-STU-010). Правила — на сервере. */
import { baseApi } from '@/api/baseApi'
import type { Charge, ChargeInput, Debtor } from './types'

const changed = ['Charges', 'Cash', 'Profit', 'CenterPeople'] as const

export const chargesApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getCharges: build.query<Charge[], { centerId: number; period: string }>({
      query: ({ centerId, period }) => ({ url: `/centers/${centerId}/charges`, params: { period } }),
      transformResponse: (r: Charge[] | null) => r ?? [],
      providesTags: ['Charges'],
    }),
    /** Свод должников по всем месяцам (GET /centers/{id}/reports/debtors). */
    getDebtors: build.query<Debtor[], number>({
      query: centerId => `/centers/${centerId}/reports/debtors`,
      transformResponse: (r: Debtor[] | null) => r ?? [],
      providesTags: ['Charges'],
    }),
    createCharge: build.mutation<Charge, { centerId: number } & ChargeInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/charges`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
    generateCharges: build.mutation<{ created: number }, { centerId: number; period: string }>({
      query: ({ centerId, period }) => ({ url: `/centers/${centerId}/charges/generate`, method: 'POST', body: { period } }),
      invalidatesTags: [...changed],
    }),
    correctCharge: build.mutation<Charge, { centerId: number; id: number; amount: number; reason: string }>({
      query: ({ centerId, id, ...body }) => ({ url: `/centers/${centerId}/charges/${id}`, method: 'PATCH', body }),
      invalidatesTags: [...changed],
    }),
    payWithPoints: build.mutation<unknown, { centerId: number; studentId: number; groupId: number; period: string; points: number }>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/points/pay`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
    transferDebt: build.mutation<{ transferred: number }, { centerId: number; studentId: number; fromGroupId: number; toGroupId: number }>({
      query: ({ centerId, studentId, ...body }) => ({ url: `/centers/${centerId}/students/${studentId}/transfer-debt`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
  }),
})

export const { useGetChargesQuery, useGetDebtorsQuery, useCreateChargeMutation, useGenerateChargesMutation, useCorrectChargeMutation, usePayWithPointsMutation, useTransferDebtMutation } = chargesApi
