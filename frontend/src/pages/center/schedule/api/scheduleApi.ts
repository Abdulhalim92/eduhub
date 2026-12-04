/* «Расписание»: занятия активных групп по дням недели с фильтрами по филиалу и преподавателю. Дни и время меняются в группе — тег Groups. */
import { baseApi } from '@/api/baseApi'
import type { ScheduleQuery, ScheduleResponse } from './types'

export const scheduleApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getSchedule: build.query<ScheduleResponse, ScheduleQuery>({
      query: ({ centerId, ...params }) => ({ url: `/centers/${centerId}/schedule`, params }),
      transformResponse: (r: ScheduleResponse): ScheduleResponse => ({ days: r.days, totals: r.totals, options: r.options }),
      providesTags: ['Groups'],
    }),
  }),
})

export const { useGetScheduleQuery } = scheduleApi
