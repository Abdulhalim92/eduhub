/* Каталог курсов платформы: список, создание черновика, публикация, снятие с публикации и цена (с причиной, BR-011). */
import { baseApi } from '@/api/baseApi'
import type { Course, CoursesListResponse, CoursesQuery, CreateCoursePayload } from './types'

const afterCourseChange = ['Courses'] as const

export const marketplaceApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getCourses: build.query<CoursesListResponse, CoursesQuery>({
      query: params => ({ url: '/marketplace/courses', params }),
      providesTags: ['Courses'],
    }),
    createCourse: build.mutation<Course, CreateCoursePayload>({
      query: body => ({ url: '/marketplace/courses', method: 'POST', body }),
      invalidatesTags: [...afterCourseChange],
    }),
    /** Только с ценой и хотя бы одним уроком (BR-013); иначе VALIDATION с перечнем недостающего. */
    publishCourse: build.mutation<Course, number>({
      query: id => ({ url: `/marketplace/courses/${id}/publish`, method: 'POST' }),
      invalidatesTags: [...afterCourseChange],
    }),
    /** Купившие центры сохраняют доступ. */
    unpublishCourse: build.mutation<Course, { id: number; reason: string }>({
      query: ({ id, reason }) => ({ url: `/marketplace/courses/${id}/unpublish`, method: 'POST', body: { reason } }),
      invalidatesTags: [...afterCourseChange],
    }),
    /** Новая цена — для новых покупок; та же цена или без причины — отказ. */
    setCoursePrice: build.mutation<Course, { id: number; price: number | null; reason: string }>({
      query: ({ id, ...body }) => ({ url: `/marketplace/courses/${id}/price`, method: 'PUT', body }),
      invalidatesTags: [...afterCourseChange],
    }),
  }),
})

export const { useGetCoursesQuery, useCreateCourseMutation, usePublishCourseMutation, useUnpublishCourseMutation, useSetCoursePriceMutation } = marketplaceApi
