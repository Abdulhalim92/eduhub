/* «Пользователи»: сотрудники и ученики одним списком; добавление ученика, блокировка и возврат доступа с причиной.
   Число учеников видно в профиле и на дашборде — после изменений они перечитываются (тег Cabinet, CTR-USR-010, критерий 5). */
import { baseApi } from '@/api/baseApi'
import type { AddStudentPayload, AddStudentResult, UsersQuery, UsersResponse, UserStatus } from './types'

export const usersApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getUsers: build.query<UsersResponse, UsersQuery>({
      query: ({ centerId, role, branch, q, page, pageSize }) => ({ url: `/centers/${centerId}/users`, params: { role, branch, q, page, pageSize } }),
      transformResponse: (r: UsersResponse): UsersResponse => ({ items: r.items, total: r.total, roles: r.roles, branches: r.branches ?? [], groups: r.groups ?? [] }),
      providesTags: ['CenterPeople'],
    }),
    addStudent: build.mutation<AddStudentResult, { centerId: number } & AddStudentPayload>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/students`, method: 'POST', body }),
      invalidatesTags: ['CenterPeople', 'Cabinet'],
    }),
    setStudentStatus: build.mutation<{ id: number; status: UserStatus }, { centerId: number; id: number; status: UserStatus; reason: string }>({
      query: ({ centerId, id, status, reason }) => ({ url: `/centers/${centerId}/students/${id}/status`, method: 'PATCH', body: { status, reason } }),
      invalidatesTags: ['CenterPeople', 'Cabinet'],
    }),
  }),
})

export const { useGetUsersQuery, useAddStudentMutation, useSetStudentStatusMutation } = usersApi
