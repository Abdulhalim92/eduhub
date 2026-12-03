/* «Инвентарь»: реестр, новый актив, выдача, невозвращённые выдачи, возврат. Проверки (модуль тарифа, держатель из центра) — на сервере. */
import { baseApi } from '@/api/baseApi'
import type { Asset, AssetIssue, HolderKind } from './types'

export const inventoryApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getAssets: build.query<Asset[], number>({
      query: centerId => `/centers/${centerId}/assets`,
      transformResponse: (r: Asset[] | null) => r ?? [],
      providesTags: ['Inventory'],
    }),
    createAsset: build.mutation<Asset, { centerId: number; name: string; category: string }>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/assets`, method: 'POST', body }),
      invalidatesTags: ['Inventory'],
    }),
    issueAsset: build.mutation<AssetIssue, { centerId: number; assetId: number; holderKind: HolderKind; holderId: number; note: string }>({
      query: ({ centerId, assetId, ...body }) => ({ url: `/centers/${centerId}/assets/${assetId}/issue`, method: 'POST', body }),
      invalidatesTags: ['Inventory'],
    }),
    getOutstanding: build.query<AssetIssue[], number>({
      query: centerId => `/centers/${centerId}/asset-issues`,
      transformResponse: (r: AssetIssue[] | null) => r ?? [],
      providesTags: ['Inventory'],
    }),
    returnAsset: build.mutation<AssetIssue, { centerId: number; issueId: number }>({
      query: ({ centerId, issueId }) => ({ url: `/centers/${centerId}/asset-issues/${issueId}/return`, method: 'POST' }),
      invalidatesTags: ['Inventory'],
    }),
  }),
})

export const { useGetAssetsQuery, useCreateAssetMutation, useIssueAssetMutation, useGetOutstandingQuery, useReturnAssetMutation } = inventoryApi
