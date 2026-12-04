/* Кабинет центра: центры для переключателя (GET /cabinet/centers) и курсы центра (GET /centers/{id}/courses). Тариф и статус меняются из кабинета платформы — тег CabinetCenters. */
import { baseApi } from '@/api/baseApi'
import type { CabinetCenter, CenterCourses } from './types'

export const cabinetApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getCabinetCenters: build.query<CabinetCenter[], void>({
      query: () => '/cabinet/centers',
      transformResponse: (r: { items: CabinetCenter[] }) => r.items,
      providesTags: ['CabinetCenters'],
    }),
    // профиль центра и раздел «Материалы и тесты»; передача и отзыв курса на платформе — тег Courses
    getCenterCourses: build.query<CenterCourses, number>({
      query: centerId => `/centers/${centerId}/courses`,
      transformResponse: (r: Partial<CenterCourses>): CenterCourses => ({ items: (r.items ?? []).filter(a => a.course), own: r.own ?? [] }),
      providesTags: ['Courses'],
    }),
  }),
})

export const { useGetCabinetCentersQuery, useGetCenterCoursesQuery } = cabinetApi
