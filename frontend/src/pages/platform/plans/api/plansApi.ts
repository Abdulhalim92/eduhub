/* «Тарифы и лимиты» (PLT-TRF-010): каталог тарифов, создание, изменение, архив. Правила (уникальное название, лимит не ниже
   использования центра, архив бесплатного тарифа и тарифа с центрами) — на сервере. */
import { baseApi } from '@/api/baseApi'
import type { CreatePlanPayload, Plan, PlanBadge, PlanResponse, PlansCatalog, PlansListResponse, UpdatePlanPayload } from './types'

/** После изменения тарифа устаревают: каталог, справочник тарифов (фильтры, смена тарифа), проценты загрузки центров и «у лимита». */
const afterPlanChange = ['Plans', 'Dictionaries', 'PlanChange', 'Attention', { type: 'Center', id: 'LIST' }] as const

/** Метки карточек — оформление каталога, а не правило тарифа: сервер их не присылает. */
function badgeOf(p: PlanResponse, active: PlanResponse[]): PlanBadge {
  if (!p.active) return null
  const premium = active.length > 1 ? active.reduce((a, b) => (b.price > a.price ? b : a)) : null
  if (premium?.id === p.id) return 'premium'
  const popular = active.filter(x => x.price > 0).reduce<PlanResponse | null>((a, b) => (!a || b.centers > a.centers ? b : a), null)
  return popular?.id === p.id ? 'popular' : null
}

export const plansApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getPlans: build.query<PlansCatalog, void>({
      query: () => '/plans',
      transformResponse: (r: PlansListResponse): PlansCatalog => {
        const byPrice = [...r.items].sort((a, b) => a.price - b.price)
        const active = byPrice.filter(p => p.active)
        const plans: Plan[] = byPrice.map(p => ({ ...p, badge: badgeOf(p, active) }))
        return { plans, active: plans.filter(p => p.active), summary: r.meta }
      },
      providesTags: ['Plans'],
    }),
    createPlan: build.mutation<PlanResponse, CreatePlanPayload>({
      query: body => ({ url: '/plans', method: 'POST', body }),
      invalidatesTags: [...afterPlanChange],
    }),
    updatePlan: build.mutation<PlanResponse, { id: string } & UpdatePlanPayload>({
      query: ({ id, ...body }) => ({ url: `/plans/${encodeURIComponent(id)}`, method: 'PATCH', body }),
      invalidatesTags: [...afterPlanChange],
    }),
  }),
})

export const { useGetPlansQuery, useCreatePlanMutation, useUpdatePlanMutation } = plansApi
