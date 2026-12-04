/* «Автоправила баллов»: список с фильтром по области, добавление, правка, включение и выключение.
   Порог 1–100 %, награда 1–10 000 — проверяет сервер. Начисление по правилам пока не выполняется (Q-019). */
import { baseApi } from '@/api/baseApi'
import type { CoinRule, CoinRuleInput, CoinRulesResponse } from './types'

export const coinRulesApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getCoinRules: build.query<CoinRulesResponse, { centerId: number; scope: string; page: number; pageSize: number }>({
      query: ({ centerId, ...params }) => ({ url: `/centers/${centerId}/coin-rules`, params }),
      transformResponse: (r: CoinRulesResponse): CoinRulesResponse => ({ items: r.items, total: r.total, scopes: r.scopes }),
      providesTags: ['CoinRules'],
    }),
    createCoinRule: build.mutation<CoinRule, { centerId: number } & CoinRuleInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/coin-rules`, method: 'POST', body }),
      invalidatesTags: ['CoinRules'],
    }),
    /** Правка полей или только включение/выключение ({ active }). */
    updateCoinRule: build.mutation<CoinRule, { centerId: number; id: number } & (CoinRuleInput | { active: boolean })>({
      query: ({ centerId, id, ...body }) => ({ url: `/centers/${centerId}/coin-rules/${id}`, method: 'PATCH', body }),
      invalidatesTags: ['CoinRules'],
    }),
  }),
})

export const { useGetCoinRulesQuery, useCreateCoinRuleMutation, useUpdateCoinRuleMutation } = coinRulesApi
