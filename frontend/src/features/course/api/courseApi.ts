/* Курс и программа: данные, модули, уроки, материалы. Права (платформа, свой курс центра, купленный — только просмотр, BR-016)
   и правила (уникальность названия, описание до 600 символов) — на сервере: canEdit приходит в ответе. */
import { baseApi } from '@/api/baseApi'
import type { CourseResponse, CourseView } from './types'

/** После изменения программы устаревают курс, каталог и списки курсов центра. */
const afterCourse = ['Courses'] as const

const toView = (r: CourseResponse): CourseView => {
  const lessons = r.content.modules.flatMap(m => m.lessons)
  const materials = lessons.flatMap(l => l.materials)
  return {
    course: r.course,
    modules: r.content.modules,
    canEdit: r.canEdit,
    kind: r.kind,
    stats: { modules: r.content.modules.length, lessons: lessons.length, materials: materials.length, tests: materials.filter(m => m.type === 'test').length },
  }
}

export const courseProgramApi = baseApi.injectEndpoints({
  endpoints: build => ({
    getCourse: build.query<CourseView, number>({
      query: id => `/courses/${id}`,
      transformResponse: toView,
      providesTags: ['Courses'],
    }),
    updateCourse: build.mutation<unknown, { id: number; title: string; direction: string; description: string }>({
      query: ({ id, ...body }) => ({ url: `/courses/${id}`, method: 'PATCH', body }),
      invalidatesTags: [...afterCourse],
    }),
    /* ---------- программа: модуль → урок → материал ---------- */
    addModule: build.mutation<unknown, { id: number; title: string }>({
      query: ({ id, title }) => ({ url: `/courses/${id}/modules`, method: 'POST', body: { title } }),
      invalidatesTags: [...afterCourse],
    }),
    renameModule: build.mutation<unknown, { id: number; moduleId: number; title: string }>({
      query: ({ id, moduleId, title }) => ({ url: `/courses/${id}/modules/${moduleId}`, method: 'PATCH', body: { title } }),
      invalidatesTags: [...afterCourse],
    }),
    /** Удаляет и уроки, и материалы модуля. */
    removeModule: build.mutation<unknown, { id: number; moduleId: number }>({
      query: ({ id, moduleId }) => ({ url: `/courses/${id}/modules/${moduleId}`, method: 'DELETE' }),
      invalidatesTags: [...afterCourse],
    }),
    addLesson: build.mutation<unknown, { id: number; moduleId: number; title: string }>({
      query: ({ id, moduleId, title }) => ({ url: `/courses/${id}/lessons`, method: 'POST', body: { moduleId, title } }),
      invalidatesTags: [...afterCourse],
    }),
    renameLesson: build.mutation<unknown, { id: number; lessonId: number; title: string }>({
      query: ({ id, lessonId, title }) => ({ url: `/courses/${id}/lessons/${lessonId}`, method: 'PATCH', body: { title } }),
      invalidatesTags: [...afterCourse],
    }),
    removeLesson: build.mutation<unknown, { id: number; lessonId: number }>({
      query: ({ id, lessonId }) => ({ url: `/courses/${id}/lessons/${lessonId}`, method: 'DELETE' }),
      invalidatesTags: [...afterCourse],
    }),
    addMaterial: build.mutation<unknown, { id: number; lessonId: number; type: string; name: string; questions: number | null }>({
      query: ({ id, ...body }) => ({ url: `/courses/${id}/materials`, method: 'POST', body }),
      invalidatesTags: [...afterCourse],
    }),
    removeMaterial: build.mutation<unknown, { id: number; materialId: number }>({
      query: ({ id, materialId }) => ({ url: `/courses/${id}/materials/${materialId}`, method: 'DELETE' }),
      invalidatesTags: [...afterCourse],
    }),
    /* ---------- покупатели, передача, заявки ---------- */
  }),
})

export const {
  useGetCourseQuery,
  useUpdateCourseMutation,
  useAddModuleMutation,
  useRenameModuleMutation,
  useRemoveModuleMutation,
  useAddLessonMutation,
  useRenameLessonMutation,
  useRemoveLessonMutation,
  useAddMaterialMutation,
  useRemoveMaterialMutation,
} = courseProgramApi
