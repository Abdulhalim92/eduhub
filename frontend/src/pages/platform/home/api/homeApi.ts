/* «Главная» (PLT-DSH-010): сводка «Требует внимания» и последние действия по центрам.
   Сводку читают и другие экраны (чипы реестра) — через этот же endpoint. */
import { baseApi } from '@/api/baseApi'
import type { ApiError } from '@/api/errors'
import type { AuditEntry } from '@/pages/platform/audit/api/types'
import type { Attention, DashboardResponse, HomeKpi } from './types'

export const homeApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getAttention: build.query<Attention, void>({
      query: () => '/dashboard',
      transformResponse: ({ kpi, attention: a }: DashboardResponse): Attention => ({
        moderation: a.moderationPending,
        expiring: a.expiring,
        churn: a.churn,
        nearLimit: a.nearLimit,
        overdraft: kpi.overdraft,
        blocked: a.blocked,
        total: a.total,
      }),
      providesTags: ['Attention'],
    }),
    /** Плитки «Главной»: отдельного метода сводки у сервера нет — собираем из реестра, тарифов и SMS-пакетов. */
    getKpi: build.query<HomeKpi, void>({
      async queryFn(_arg, _api, _extra, fetchWithBQ) {
        const [centers, plans, sms] = await Promise.all([
          fetchWithBQ({ url: '/centers', params: { page: 1, pageSize: 1 } }),
          fetchWithBQ('/plans'),
          fetchWithBQ('/sms/packages'),
        ])
        const error = centers.error ?? plans.error ?? sms.error
        if (error) return { error: error as ApiError }
        const c = (centers.data as { platformTotal: number; meta: { activeSubs: number; newMonth: number } })
        const p = (plans.data as { meta: { mrr: number; paidCenters: number } }).meta
        const s = (sms.data as { meta: { total: number; low: number } }).meta
        return {
          data: {
            centers: c.platformTotal,
            newMonth: c.meta.newMonth,
            activeSubs: c.meta.activeSubs,
            activeSharePct: c.platformTotal ? Math.round((c.meta.activeSubs / c.platformTotal) * 100) : 0,
            mrr: p.mrr,
            paidCenters: p.paidCenters,
            smsLeft: s.total,
            smsLowPackages: s.low,
          },
        }
      },
      providesTags: [{ type: 'Center', id: 'LIST' }, 'Plans', 'Sms'],
    }),
    /** Последние события журнала аудита по центрам (GET /centers/activity). */
    getRecentActivity: build.query<AuditEntry[], number>({
      query: limit => ({ url: '/centers/activity', params: { page: 1, pageSize: limit } }),
      transformResponse: (r: { items: AuditEntry[] }) => r.items,
      providesTags: [{ type: 'Center', id: 'LIST' }, 'Audit'],
    }),
  }),
})

export const { useGetAttentionQuery, useGetKpiQuery, useGetRecentActivityQuery } = homeApi
