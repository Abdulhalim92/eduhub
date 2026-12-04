/* «Дашборд» кабинета центра: показатели, посещаемость по дням, ближайшие занятия, малозаполненные группы, филиалы. */
import { baseApi } from '@/api/baseApi'
import type { Dashboard, DashboardResponse } from './types'

export const dashboardApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getDashboard: build.query<Dashboard, number>({
      query: centerId => `/centers/${centerId}/dashboard`,
      transformResponse: (r: DashboardResponse): Dashboard => ({ ...r, upcoming: r.upcoming?.slice(0, 3) ?? null, lowFill: r.lowFill.slice(0, 3) }),
      providesTags: ['Cabinet'],
    }),
  }),
})

export const { useGetDashboardQuery } = dashboardApi
