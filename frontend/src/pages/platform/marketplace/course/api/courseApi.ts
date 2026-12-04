/* Страница курса (платформа): покупатели и отзыв доступа, заявки центров, передача центру. Данные и программа — features/course.
   Правила (уникальность названия, описание до 600 символов, повторная передача, баланс) — на сервере. */
import { baseApi, centerListTags } from '@/api/baseApi'
import type { Buyer, RequestAction, RequestsResponse, RequestStatus } from './types'

/** После передач устаревают курс, каталог, счета и баланс центра. */
const afterMoney = ['Courses', 'Invoice', 'Finance', ...centerListTags] as const

export const courseApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getBuyers: build.query<Buyer[], number>({
      query: id => `/marketplace/courses/${id}/buyers`,
      transformResponse: (r: { items: Buyer[] }) => r.items,
      providesTags: ['Courses'],
    }),
    revokeAccess: build.mutation<unknown, { accessId: number; reason: string }>({
      query: ({ accessId, reason }) => ({ url: `/marketplace/access/${accessId}/revoke`, method: 'POST', body: { reason } }),
      invalidatesTags: ['Courses'],
    }),
    /** Передача без заявки: счётом, списанием с баланса или бесплатно по причине (PLT-MKT-080). */
    grantCourse: build.mutation<unknown, { courseId: number; centerId: number; mode: 'invoice' | 'balance' | 'bonus'; reason: string }>({
      query: ({ courseId, ...body }) => ({ url: `/marketplace/courses/${courseId}/grants`, method: 'POST', body }),
      invalidatesTags: [...afterMoney],
    }),
    getCourseRequests: build.query<RequestsResponse, { courseId: number; status: 'all' | RequestStatus }>({
      query: params => ({ url: '/marketplace/requests', params }),
      providesTags: ['Courses'],
    }),
    processRequest: build.mutation<unknown, { id: number; action: RequestAction; reason: string }>({
      query: ({ id, ...body }) => ({ url: `/marketplace/requests/${id}/process`, method: 'POST', body }),
      invalidatesTags: [...afterMoney],
    }),
  }),
})

export const { useGetBuyersQuery, useRevokeAccessMutation, useGrantCourseMutation, useGetCourseRequestsQuery, useProcessRequestMutation } = courseApi
