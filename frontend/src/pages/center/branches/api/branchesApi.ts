/* «Филиалы и каталог»: заявки на публикацию, геокодер (точка по адресу), отправка и повторная отправка после доработки.
   Лимит филиалов тарифа, координаты, описания — проверяет сервер; заявка попадает в очередь модерации платформы. */
import { baseApi } from '@/api/baseApi'
import type { BranchesResponse, BranchInput, BranchRequest, Point } from './types'

export const branchesApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getBranches: build.query<BranchesResponse, number>({
      query: centerId => `/centers/${centerId}/branches`,
      transformResponse: (r: BranchesResponse): BranchesResponse => ({ items: r.items, meta: r.meta, cities: r.cities ?? [] }),
      providesTags: ['Moderation'],
    }),
    geocode: build.query<Point, { city: string; address: string }>({
      query: params => ({ url: '/geocode', params }),
    }),
    submitBranch: build.mutation<BranchRequest, { centerId: number } & BranchInput>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/branches`, method: 'POST', body }),
      invalidatesTags: ['Moderation', 'Cabinet', 'Groups'],
    }),
    resubmitBranch: build.mutation<BranchRequest, { centerId: number; id: number } & BranchInput>({
      query: ({ centerId, id, ...body }) => ({ url: `/centers/${centerId}/branches/${id}`, method: 'PUT', body }),
      invalidatesTags: ['Moderation', 'Cabinet'],
    }),
  }),
})

export const { useGetBranchesQuery, useLazyGeocodeQuery, useSubmitBranchMutation, useResubmitBranchMutation } = branchesApi
