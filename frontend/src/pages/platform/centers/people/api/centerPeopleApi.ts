/* «Состав центра» (PLT-CTR-060): группы, ученики (без телефонов) и сотрудники центра для SuperAdmin.
   Ответ сервера — backend/internal/modules/cabinet/people.go. */
import { baseApi } from '@/api/baseApi'
import type { CenterDto } from '@/features/centers/api/types'

export interface PeopleGroup {
  id: number
  name: string
  course: string
  branch: string
  teacher: string
  status: string
  members: number
  capacity: number
}

export interface PeopleStudent {
  id: number
  name: string
  status: 'active' | 'blocked'
  groupId: number | null
}

export interface PeopleStaff {
  id: number
  name: string
  role: string
  status: string
}

export interface CenterPeople {
  center: CenterDto
  groups: PeopleGroup[]
  students: PeopleStudent[]
  staff: PeopleStaff[]
}

export const centerPeopleApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getCenterPeople: build.query<CenterPeople, number>({
      query: centerId => `/centers/${centerId}/people`,
      transformResponse: (r: CenterPeople): CenterPeople => ({ center: r.center, groups: r.groups ?? [], students: r.students ?? [], staff: r.staff ?? [] }),
      providesTags: (_r, _e, id) => [{ type: 'Center', id }, 'CenterPeople', 'Groups'],
    }),
  }),
})

export const { useGetCenterPeopleQuery } = centerPeopleApi
