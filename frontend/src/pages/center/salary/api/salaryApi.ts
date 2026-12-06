/* «Зарплата сотрудников»: схемы расчёта (по умолчанию и для группы) и ведомость начислений за проведённые занятия.
   Ручных начислений и выплат на сервере нет. */
import { baseApi } from '@/api/baseApi'
import type { SalaryAccrual, SalaryScheme, SchemeInput, Teacher } from './types'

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
  }),
})

export const { useGetTeachersQuery, useGetSchemesQuery, useSaveSchemeMutation, useGetAccrualsQuery } = salaryApi
