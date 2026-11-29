/* «Группы»: список с фильтрами, страница группы, создание и правка (проверки BR-024 и мест — на сервере), состав группы.
   Группы видны в расписании, на дашборде (малозаполненные) и в списке пользователей (филиал ученика) — теги Groups, Cabinet, CenterPeople. */
import { baseApi } from '@/api/baseApi'
import type { GroupDetail, GroupInput, GroupsQuery, GroupsResponse } from './types'

const changed = ['Groups', 'Cabinet', 'CenterPeople'] as const

export const groupsApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getGroups: build.query<GroupsResponse, GroupsQuery>({
      query: ({ centerId, ...params }) => ({ url: `/centers/${centerId}/groups`, params }),
      transformResponse: (r: GroupsResponse): GroupsResponse => ({ items: r.items, total: r.total, options: r.options }),
      providesTags: ['Groups'],
    }),
    getGroup: build.query<GroupDetail, { centerId: number; id: number }>({
      query: ({ centerId, id }) => `/centers/${centerId}/groups/${id}`,
      transformResponse: (r: GroupDetail): GroupDetail => ({ group: r.group, students: r.students ?? [], available: r.available ?? [], options: r.options }),
      providesTags: ['Groups'],
    }),
    createGroup: build.mutation<{ id: number }, { centerId: number } & GroupInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/groups`, method: 'POST', body }),
      invalidatesTags: [...changed],
    }),
    updateGroup: build.mutation<{ id: number }, { centerId: number; id: number } & GroupInput>({
      query: ({ centerId, id, ...body }) => ({ url: `/centers/${centerId}/groups/${id}`, method: 'PATCH', body }),
      invalidatesTags: [...changed],
    }),
    addGroupStudent: build.mutation<unknown, { centerId: number; id: number; studentId: number }>({
      query: ({ centerId, id, studentId }) => ({ url: `/centers/${centerId}/groups/${id}/students`, method: 'POST', body: { studentId } }),
      invalidatesTags: [...changed],
    }),
    removeGroupStudent: build.mutation<unknown, { centerId: number; id: number; studentId: number }>({
      query: ({ centerId, id, studentId }) => ({ url: `/centers/${centerId}/groups/${id}/students/${studentId}`, method: 'DELETE' }),
      invalidatesTags: [...changed],
    }),
  }),
})

export const { useGetGroupsQuery, useGetGroupQuery, useCreateGroupMutation, useUpdateGroupMutation, useAddGroupStudentMutation, useRemoveGroupStudentMutation } = groupsApi
