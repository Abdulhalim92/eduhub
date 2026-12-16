/* «Зарплата сотрудников»: схемы расчёта (по умолчанию и для группы), начисления за проведённые занятия,
   ручные записи (аванс, штраф, премия) и отметки выплаты. Записи и выплаты меняют отчёт о прибыли (тег Profit). */
import { baseApi } from '@/api/baseApi'
import type { SalaryAccrual, SalaryEntry, SalaryEntryInput, SalaryPayout, SalaryScheme, SchemeInput, Teacher } from './types'

export const salaryApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getTeachers: build.query<Teacher[], number>({
      query: centerId => ({ url: `/centers/${centerId}/staff`, params: { role: 'teacher', page: 1, pageSize: 100 } }),
      transformResponse: (r: { items: { id: number; name: string; status: string }[] | null }) => (r.items ?? []).map(s => ({ id: s.id, name: s.name, active: s.status === 'active' })),
      providesTags: ['CenterPeople'],
    }),
    getSchemes: build.query<SalaryScheme[], { centerId: number; teacherId?: number }>({
      query: ({ centerId, teacherId }) => ({ url: `/centers/${centerId}/salary/schemes`, params: teacherId ? { teacherId } : {} }),
      transformResponse: (r: SalaryScheme[] | null) => r ?? [],
      providesTags: ['Salary'],
    }),
    saveScheme: build.mutation<SalaryScheme, { centerId: number } & SchemeInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/salary/schemes`, method: 'PUT', body }),
      invalidatesTags: ['Salary'],
    }),
    getAccruals: build.query<SalaryAccrual[], { centerId: number; teacherId?: number; from: string; to: string }>({
      query: ({ centerId, teacherId, from, to }) => ({ url: `/centers/${centerId}/salary/accruals`, params: { from, to, ...(teacherId ? { teacherId } : {}) } }),
      transformResponse: (r: SalaryAccrual[] | null) => r ?? [],
      providesTags: ['Salary'],
    }),
    getEntries: build.query<SalaryEntry[], { centerId: number; period: string; teacherId?: number }>({
      query: ({ centerId, period, teacherId }) => ({ url: `/centers/${centerId}/salary/entries`, params: { period, ...(teacherId ? { teacherId } : {}) } }),
      transformResponse: (r: SalaryEntry[] | null) => r ?? [],
      providesTags: ['Salary'],
    }),
    createEntry: build.mutation<SalaryEntry, { centerId: number } & SalaryEntryInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/salary/entries`, method: 'POST', body }),
      invalidatesTags: ['Salary', 'Profit'],
    }),
    getPayouts: build.query<SalaryPayout[], { centerId: number; period: string; teacherId?: number }>({
      query: ({ centerId, period, teacherId }) => ({ url: `/centers/${centerId}/salary/payouts`, params: { period, ...(teacherId ? { teacherId } : {}) } }),
      transformResponse: (r: SalaryPayout[] | null) => r ?? [],
      providesTags: ['Salary'],
    }),
    markPayout: build.mutation<SalaryPayout, { centerId: number; teacherId: number; period: string }>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/salary/payouts`, method: 'POST', body }),
      invalidatesTags: ['Salary', 'Profit'],
    }),
  }),
})

export const {
  useGetTeachersQuery,
  useGetSchemesQuery,
  useSaveSchemeMutation,
  useGetAccrualsQuery,
  useGetEntriesQuery,
  useCreateEntryMutation,
  useGetPayoutsQuery,
  useMarkPayoutMutation,
} = salaryApi
