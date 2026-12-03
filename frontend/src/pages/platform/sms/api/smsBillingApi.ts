/* «Биллинг SMS»: каталог пакетов со сводкой, изменение пакета, история продаж (серверные страницы).
   Начисление пакета центру — общее для нескольких экранов: features/sms/api/smsApi.ts. */
import { baseApi } from '@/api/baseApi'
import type { SmsPackage } from '@/features/sms/api/types'
import type { SalesQuery, SalesResponse, SmsCatalog, UpdatePackagePayload } from './types'

export const smsBillingApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getSmsCatalog: build.query<SmsCatalog, void>({
      query: () => '/sms/packages',
      transformResponse: (r: { items: SmsPackage[]; meta: SmsCatalog['summary'] }): SmsCatalog => ({ packages: r.items, summary: r.meta }),
      providesTags: ['Sms'],
    }),
    getSmsSales: build.query<SalesResponse, SalesQuery>({
      query: params => ({ url: '/sms/sales', params }),
      providesTags: ['Sms'],
    }),
    updateSmsPackage: build.mutation<SmsPackage, { id: string } & UpdatePackagePayload>({
      query: ({ id, ...body }) => ({ url: `/sms/packages/${encodeURIComponent(id)}`, method: 'PUT', body }),
      invalidatesTags: ['Sms'],
    }),
  }),
})

export const { useGetSmsCatalogQuery, useGetSmsSalesQuery, useUpdateSmsPackageMutation } = smsBillingApi
