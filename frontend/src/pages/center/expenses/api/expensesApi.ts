/* «Расходы и прибыль»: расходы за месяц (добавить, сторнировать с причиной), регулярные расходы (создать, выключить,
   провести за месяц), отчёт о прибыли. Правила — на сервере. */
import { baseApi } from '@/api/baseApi'
import type { Expense, ExpenseInput, ProfitReport, Recurring } from './types'

const changed = ['Expenses', 'Profit'] as const

export const expensesApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getExpenses: build.query<{ items: Expense[]; categories: string[] }, { centerId: number; period: string }>({
      query: ({ centerId, period }) => ({ url: `/centers/${centerId}/expenses`, params: { period } }),
      transformResponse: (r: { items: Expense[] | null; categories: string[] | null }) => ({ items: r.items ?? [], categories: r.categories ?? [] }),
      providesTags: ['Expenses'],
    }),
    addExpense: build.mutation<Expense, { centerId: number } & ExpenseInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/expenses`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
    reverseExpense: build.mutation<Expense, { centerId: number; id: number; reason: string }>({
      query: ({ centerId, id, reason }) => ({ url: `/centers/${centerId}/expenses/${id}/reverse`, method: 'POST', body: { reason } }),
      invalidatesTags: [...changed],
    }),
    getRecurring: build.query<Recurring[], number>({
      query: centerId => `/centers/${centerId}/expenses/recurring`,
      transformResponse: (r: Recurring[] | null) => r ?? [],
      providesTags: ['Expenses'],
    }),
    createRecurring: build.mutation<Recurring, { centerId: number; category: string; amount: number; note: string }>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/expenses/recurring`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
    disableRecurring: build.mutation<unknown, { centerId: number; id: number }>({
      query: ({ centerId, id }) => ({ url: `/centers/${centerId}/expenses/recurring/${id}/disable`, method: 'POST' }),
      invalidatesTags: [...changed],
    }),
    runRecurring: build.mutation<{ created: number }, { centerId: number; period: string }>({
      query: ({ centerId, period }) => ({ url: `/centers/${centerId}/expenses/recurring/run`, method: 'POST', body: { period } }),
      invalidatesTags: [...changed],
    }),
    getProfit: build.query<ProfitReport, { centerId: number; period: string }>({
      query: ({ centerId, period }) => ({ url: `/centers/${centerId}/reports/profit`, params: { period } }),
      transformResponse: (r: ProfitReport) => ({ ...r, byMethod: r.byMethod ?? {}, reversals: r.reversals ?? [] }),
      providesTags: ['Profit'],
    }),
  }),
})

export const {
  useGetExpensesQuery,
  useAddExpenseMutation,
  useReverseExpenseMutation,
  useGetRecurringQuery,
  useCreateRecurringMutation,
  useDisableRecurringMutation,
  useRunRecurringMutation,
  useGetProfitQuery,
} = expensesApi
