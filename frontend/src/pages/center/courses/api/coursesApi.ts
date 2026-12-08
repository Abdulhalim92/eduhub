/* «Материалы и тесты»: каталог платформы, заявки на курс (подать, отменить до счёта, оплатить онлайн), собственный курс.
   Купленные и собственные курсы — useGetCenterCoursesQuery (features/cabinet). Правила (BR-012, BR-014, дубли заявок) — на сервере. */
import { baseApi } from '@/api/baseApi'
import type { CenterRequest, CourseCatalog, OwnCoursePayload } from './types'

export const centerCoursesApi = baseApi.injectEndpoints({
  endpoints: build => ({
    /** Каталог платформы и справочник направлений курсов (для формы собственного курса). */
    getCatalog: build.query<CourseCatalog, number>({
      query: centerId => `/centers/${centerId}/courses/catalog`,
      providesTags: ['Courses'],
    }),
    getCenterRequests: build.query<CenterRequest[], number>({
      query: centerId => `/centers/${centerId}/course-requests`,
      transformResponse: (r: { items: CenterRequest[] }) => r.items,
      providesTags: ['Courses'],
    }),
    createRequest: build.mutation<CenterRequest, { centerId: number; courseId: number; note: string }>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/course-requests`, method: 'POST', body }),
      invalidatesTags: ['Courses'],
    }),
    cancelRequest: build.mutation<unknown, { centerId: number; id: number }>({
      query: ({ centerId, id }) => ({ url: `/centers/${centerId}/course-requests/${id}`, method: 'DELETE' }),
      invalidatesTags: ['Courses'],
    }),
    /** Оплата выставленного счёта онлайн: после оплаты курс появляется в «Моих методиках» (PLT-MKT-090, критерий 2). */
    payRequestOnline: build.mutation<CenterRequest, { centerId: number; id: number }>({
      query: ({ centerId, id }) => ({ url: `/centers/${centerId}/course-requests/${id}/pay-online`, method: 'POST' }),
      invalidatesTags: ['Courses', 'Cabinet', 'Invoice'],
    }),
    createOwnCourse: build.mutation<{ id: number; title: string }, { centerId: number } & OwnCoursePayload>({
      query: ({ centerId, ...body }) => ({ url: `/centers/${centerId}/courses`, method: 'POST', body }),
      invalidatesTags: ['Courses'],
    }),
  }),
})

export const { useGetCatalogQuery, useGetCenterRequestsQuery, useCreateRequestMutation, useCancelRequestMutation, usePayRequestOnlineMutation, useCreateOwnCourseMutation } =
  centerCoursesApi
