/* «Эквайринг»: подключения шлюза (создать — ключ подписи показывается один раз) и несопоставленные поступления. */
import { baseApi } from '@/api/baseApi'
import type { Connection, Unmatched } from './types'

export const acquiringApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getConnections: build.query<Connection[], number>({
      query: centerId => `/centers/${centerId}/acquiring/connections`,
      transformResponse: (r: Connection[] | null) => r ?? [],
      providesTags: ['Acquiring'],
    }),
    createConnection: build.mutation<Connection, number>({
      query: centerId => ({ url: `/centers/${centerId}/acquiring/connections`, method: 'POST' }),
      invalidatesTags: ['Acquiring'],
    }),
    getUnmatched: build.query<Unmatched[], number>({
      query: centerId => `/centers/${centerId}/acquiring/unmatched`,
      transformResponse: (r: Unmatched[] | null) => r ?? [],
      providesTags: ['Acquiring'],
    }),
  }),
})

export const { useGetConnectionsQuery, useCreateConnectionMutation, useGetUnmatchedQuery } = acquiringApi
