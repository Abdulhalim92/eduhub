/* Справочники кабинета для финансовых форм и списков: действующие группы, состав группы, имена учеников.
   Сервер отдаёт в начислениях и платежах только studentId и groupId — имена подставляются отсюда.
   Страница сервера — не больше 100 записей: у центра с большим числом учеников часть имён будет «Ученик №…». */
import { baseApi } from '@/api/baseApi'

export interface DirectoryGroup {
  id: number
  name: string
  /** Цена группы в месяц, сомони; 0 — не задана. */
  price: number
}

export interface DirectoryStudent {
  id: number
  name: string
  phone: string
}

export const directoryApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getGroupDirectory: build.query<DirectoryGroup[], number>({
      query: centerId => ({ url: `/centers/${centerId}/groups`, params: { status: 'active', page: 1, pageSize: 100 } }),
      transformResponse: (r: { items: DirectoryGroup[] }) => r.items.map(g => ({ id: g.id, name: g.name, price: g.price ?? 0 })),
      providesTags: ['Groups'],
    }),
    getGroupStudents: build.query<DirectoryStudent[], { centerId: number; groupId: number }>({
      query: ({ centerId, groupId }) => `/centers/${centerId}/groups/${groupId}`,
      transformResponse: (r: { students: DirectoryStudent[] }) => (r.students ?? []).map(s => ({ id: s.id, name: s.name, phone: s.phone })),
      providesTags: ['Groups', 'CenterPeople'],
    }),
    getStudentNames: build.query<Record<number, string>, number>({
      query: centerId => ({ url: `/centers/${centerId}/users`, params: { role: 'student', page: 1, pageSize: 100 } }),
      transformResponse: (r: { items: { kind: string; id: number; name: string }[] }) => Object.fromEntries(r.items.filter(u => u.kind === 'student').map(u => [u.id, u.name])),
      providesTags: ['CenterPeople'],
    }),
    getStaffDirectory: build.query<DirectoryStudent[], number>({
      query: centerId => ({ url: `/centers/${centerId}/staff`, params: { page: 1, pageSize: 100 } }),
      transformResponse: (r: { items: DirectoryStudent[] }) => r.items.map(s => ({ id: s.id, name: s.name, phone: s.phone })),
      providesTags: ['CenterPeople'],
    }),
  }),
})

export const { useGetGroupDirectoryQuery, useGetGroupStudentsQuery, useGetStudentNamesQuery, useGetStaffDirectoryQuery } = directoryApi
