/* «Сотрудники»: список с лимитом тарифа, добавление (сверх лимита — отказ, BR-023) и увольнение с причиной.
   Состав по ролям и число сотрудников видны в профиле — после изменений он перечитывается (тег Cabinet). */
import { baseApi } from '@/api/baseApi'
import type { AddStaffPayload, AddStaffResult, StaffMember, StaffQuery, StaffResponse } from './types'

export const staffApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getStaff: build.query<StaffResponse, StaffQuery>({
      query: ({ centerId, role, q, page, pageSize }) => ({ url: `/centers/${centerId}/staff`, params: { role, q, page, pageSize } }),
      transformResponse: (r: StaffResponse): StaffResponse => ({ items: r.items, total: r.total, roles: r.roles, counts: r.counts ?? {}, meta: r.meta }),
      providesTags: ['CenterPeople'],
    }),
    addStaff: build.mutation<AddStaffResult, { centerId: number } & AddStaffPayload>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/staff`, method: 'POST', body }),
      invalidatesTags: ['CenterPeople', 'Cabinet'],
    }),
    removeStaff: build.mutation<StaffMember, { centerId: number; id: number; reason: string }>({
      query: ({ centerId, id, reason }) => ({ url: `/centers/${centerId}/staff/${id}`, method: 'DELETE', body: { reason } }),
      invalidatesTags: ['CenterPeople', 'Cabinet'],
    }),
  }),
})

export const { useGetStaffQuery, useAddStaffMutation, useRemoveStaffMutation } = staffApi
