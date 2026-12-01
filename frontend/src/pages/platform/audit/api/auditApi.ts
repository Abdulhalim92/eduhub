/* «Журнал аудита»: только чтение, поиск и фильтры на сервере, страницы — на сервере. Доступ — SuperAdmin. */
import { baseApi } from '@/api/baseApi'
import type { AuditQuery, AuditResponse } from './types'

export const auditApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getAudit: build.query<AuditResponse, AuditQuery>({
      query: params => ({ url: '/audit', params }),
      transformResponse: (r: AuditResponse): AuditResponse => ({ items: r.items, total: r.total, allTotal: r.allTotal, actions: r.actions ?? [] }),
      providesTags: ['Audit'],
    }),
  }),
})

export const { useGetAuditQuery } = auditApi
