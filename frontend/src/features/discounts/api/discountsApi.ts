/* Скидки центра: правила (создать, архивировать) и назначения ученику (назначить, всей семье, отменить).
   Скидка применяется к начислениям отдельной строкой (CTR-FIN-050). Проверки — на сервере. */
import { baseApi } from '@/api/baseApi'
import type { DiscountAssignment, DiscountRule, DiscountRuleInput, FamilyAssignResult } from './types'

const changed = ['Discounts', 'Charges', 'Profit'] as const

export const discountsApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getDiscountRules: build.query<DiscountRule[], number>({
      query: centerId => `/centers/${centerId}/discount-rules`,
      transformResponse: (r: DiscountRule[] | null) => r ?? [],
      providesTags: ['Discounts'],
    }),
    createDiscountRule: build.mutation<DiscountRule, { centerId: number } & DiscountRuleInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/discount-rules`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
    archiveDiscountRule: build.mutation<unknown, { centerId: number; id: number }>({
      query: ({ centerId, id }) => ({ url: `/centers/${centerId}/discount-rules/${id}/archive`, method: 'POST' }),
      invalidatesTags: [...changed],
    }),
    getStudentDiscounts: build.query<DiscountAssignment[], { centerId: number; studentId: number }>({
      query: ({ centerId, studentId }) => `/centers/${centerId}/students/${studentId}/discounts`,
      transformResponse: (r: DiscountAssignment[] | null) => r ?? [],
      providesTags: ['Discounts'],
    }),
    assignDiscount: build.mutation<DiscountAssignment, { centerId: number; studentId: number; ruleId: number; reason: string }>({
      query: ({ centerId, studentId, ...body }) => ({ url: `/centers/${centerId}/students/${studentId}/discounts`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
    assignFamilyDiscount: build.mutation<FamilyAssignResult, { centerId: number; studentId: number; ruleId: number; reason: string }>({
      query: ({ centerId, studentId, ...body }) => ({ url: `/centers/${centerId}/students/${studentId}/family-discounts`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
    revokeDiscount: build.mutation<unknown, { centerId: number; assignmentId: number }>({
      query: ({ centerId, assignmentId }) => ({ url: `/centers/${centerId}/discount-assignments/${assignmentId}/revoke`, method: 'POST' }),
      invalidatesTags: [...changed],
    }),
  }),
})

export const {
  useGetDiscountRulesQuery,
  useCreateDiscountRuleMutation,
  useArchiveDiscountRuleMutation,
  useGetStudentDiscountsQuery,
  useAssignDiscountMutation,
  useAssignFamilyDiscountMutation,
  useRevokeDiscountMutation,
} = discountsApi
