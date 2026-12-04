/* «Аналитика»: рейтинг учеников по баллам с итогами и фильтрами (группа, диапазон баллов, поиск). Только просмотр (BR-030). */
import { baseApi } from '@/api/baseApi'
import type { AnalyticsQuery, AnalyticsResponse, RatedStudent } from './types'

export const analyticsApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getAnalytics: build.query<AnalyticsResponse, AnalyticsQuery>({
      query: ({ centerId, ...params }) => ({ url: `/centers/${centerId}/analytics`, params }),
      transformResponse: (r: Omit<AnalyticsResponse, 'items'> & { items: Omit<RatedStudent, 'rank'>[]; page: number; pageSize: number }): AnalyticsResponse => ({
        items: r.items.map((s, i) => ({ ...s, rank: (r.page - 1) * r.pageSize + i + 1 })),
        total: r.total,
        totals: r.totals,
        groups: r.groups ?? [],
      }),
      providesTags: ['CenterPeople', 'Groups'],
    }),
  }),
})

export const { useGetAnalyticsQuery } = analyticsApi
