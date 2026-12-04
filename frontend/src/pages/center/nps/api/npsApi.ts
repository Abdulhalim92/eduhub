/* «Отзывы (NPS)»: только чтение, фильтры и страницы — на сервере. */
import { baseApi } from '@/api/baseApi'
import type { NpsList, NpsQuery } from './types'

export const npsApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getNps: build.query<NpsList, NpsQuery>({
      query: ({ centerId, ...params }) => ({ url: `/centers/${centerId}/nps`, params }),
      transformResponse: (r: NpsList) => ({ items: r.items ?? [], summary: r.summary, total: r.total }),
      providesTags: ['Nps'],
    }),
  }),
})

export const { useGetNpsQuery } = npsApi
