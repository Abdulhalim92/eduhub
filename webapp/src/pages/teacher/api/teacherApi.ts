/* Кабинет преподавателя: расписание, занятие и журнал (LRN-TCH-010, LRN-TCH-020), группы, курс группы для темы, начисления,
   баллы группы (LRN-TCH-040), тесты (LRN-TCH-030), ДЗ и достижения группы (только чтение).
   Окно отметок (BR-046) проверяет сервер: вне окна — CONFLICT «Сначала начните урок» / «Журнал занятия закрыт». */
import { baseApi } from '@/api/baseApi'
import type { ApiError } from '@/api/errors'
import { idempotencyHeader } from '@/lib/idempotency'
import type {
  AttendanceEntry,
  CourseResponse,
  CourseCard,
  CourseFieldsRequest,
  AttachCourseRequest,
  CreateTestRequest,
  IssueCourseTestRequest,
  GroupMaterials,
  GroupMaterialDetail,
  VisibilityRequest,
  GrantPointsRequest,
  GrantPointsResult,
  GroupAchievement,
  LessonStory,
  GroupLessonsResponse,
  HomeworkPage,
  CreateHomeworkRequest,
  HomeworkSubmission,
  ReviewRequest,
  TeacherHomework,
  PointBudget,
  TeacherTest,
  TeacherTestItem,
  TestResult,
  TestSettings,
  Lesson,
  LessonDetail,
  SalaryAccrualsResponse,
  SalaryForecast,
  TeacherScheme,
  SalaryMonth,
  SalaryPayout,
  IncomeCertificate,
  PayoutMethod,
  PayoutMethodRequest,
  TeacherRatings,
  ScheduleItem,
  TeacherGroup,
  TeacherGroupDetail,
  TeacherStudentCard,
  PointGrantsPage,
  TopicRequest,
} from './types'

export const teacherApi = baseApi.injectEndpoints({
  endpoints: build => ({
    /** Даты — YYYY-MM-DD включительно. */
    teacherSchedule: build.query<ScheduleItem[], { from: string; to: string }>({
      query: params => ({ url: '/me/teacher/schedule', params }),
      transformResponse: (r: ScheduleItem[] | null) => r ?? [],
      providesTags: ['TeacherSchedule'],
    }),
    teacherGroups: build.query<TeacherGroup[], void>({
      query: () => '/me/teacher/groups',
      transformResponse: (r: TeacherGroup[] | null) => r ?? [],
      providesTags: ['TeacherGroup'],
    }),
    teacherGroup: build.query<TeacherGroupDetail, number>({
      query: id => `/me/teacher/groups/${id}`,
      providesTags: (_r, _e, id) => [{ type: 'TeacherGroup', id }],
    }),
    /** Карточка ученика своей группы (LRN-TCH-070). */
    teacherStudent: build.query<TeacherStudentCard, { groupId: number; studentId: number }>({
      query: ({ groupId, studentId }) => `/me/teacher/groups/${groupId}/students/${studentId}`,
      providesTags: (_r, _e, a) => [{ type: 'TeacherStudent', id: a.studentId }],
    }),
    /** История бюджета баллов группы, новые первыми, по 10. */
    groupPointGrants: build.query<PointGrantsPage, { groupId: number; page: number }>({
      query: ({ groupId, page }) => ({ url: `/me/teacher/groups/${groupId}/point-grants`, params: { page } }),
      providesTags: (_r, _e, a) => [{ type: 'PointGrants', id: a.groupId }],
    }),
    teacherLesson: build.query<LessonDetail, number>({
      query: id => `/me/teacher/lessons/${id}`,
      providesTags: (_r, _e, id) => [{ type: 'TeacherLesson', id }],
    }),
    /** «Начать урок» у сохранённого занятия. Повтор время начала не меняет. */
    startLesson: build.mutation<Lesson, number>({
      query: id => ({ url: `/me/teacher/lessons/${id}/start`, method: 'POST' }),
      invalidatesTags: (_r, e, id) => (e ? [] : ['TeacherSchedule', { type: 'TeacherLesson', id }]),
    }),
    /** «Начать урок» по слоту расписания на сегодня: сервер создаёт занятие, если его нет, и начинает его. */
    startSlot: build.mutation<Lesson, { groupId: number; date: string }>({
      query: ({ groupId, date }) => ({ url: `/me/teacher/groups/${groupId}/lessons/start`, method: 'POST', body: { date } }),
      invalidatesTags: (_r, e) => (e ? [] : ['TeacherSchedule']),
    }),
    finishLesson: build.mutation<Lesson, number>({
      query: id => ({ url: `/me/teacher/lessons/${id}/finish`, method: 'POST' }),
      invalidatesTags: (_r, e, id) => (e ? [] : ['TeacherSchedule', 'Salary', { type: 'TeacherLesson', id }]),
    }),
    /** Отметки одним запросом; ответ — занятие с обновлёнными отметками. */
    saveAttendance: build.mutation<LessonDetail, { id: number; entries: AttendanceEntry[] }>({
      query: ({ id, entries }) => ({ url: `/me/teacher/lessons/${id}/attendance`, method: 'PUT', body: { entries } }),
      async onQueryStarted({ id }, { dispatch, queryFulfilled }) {
        const { data } = await queryFulfilled.catch(() => ({ data: undefined }))
        if (data) dispatch(teacherApi.util.upsertQueryData('teacherLesson', id, data))
      },
    }),
    saveTopic: build.mutation<Lesson, { id: number } & TopicRequest>({
      query: ({ id, ...body }) => ({ url: `/me/teacher/lessons/${id}/topic`, method: 'PUT', body }),
      invalidatesTags: (_r, e, { id }) => (e ? [] : [{ type: 'TeacherLesson', id }]),
    }),
    /** Курс группы — источник тем занятия. Нет доступа к курсу — тема только своим текстом. */
    course: build.query<CourseResponse, number>({
      query: id => `/courses/${id}`,
      providesTags: (_r, _e, id) => [{ type: 'Courses', id }],
    }),
    /** «Мои курсы»: личные курсы преподавателя в центре. */
    myCourses: build.query<CourseCard[], void>({
      query: () => '/me/teacher/courses',
      transformResponse: (r: { items: CourseCard[] | null }) => r.items ?? [],
      providesTags: [{ type: 'Courses', id: 'mine' }],
    }),
    /** «Каталог центра»: курсы центра, на которые есть разрешение (BR-043), только просмотр. */
    centerCatalog: build.query<CourseCard[], void>({
      query: () => '/me/teacher/catalog',
      transformResponse: (r: { items: CourseCard[] | null }) => r.items ?? [],
      providesTags: [{ type: 'Courses', id: 'catalog' }],
    }),
    createCourse: build.mutation<CourseCard, CourseFieldsRequest>({
      query: body => ({ url: '/me/teacher/courses', method: 'POST', body }),
      invalidatesTags: (_r, e) => (e ? [] : [{ type: 'Courses', id: 'mine' }]),
    }),
    updateCourse: build.mutation<CourseResponse, { id: number } & CourseFieldsRequest>({
      query: ({ id, ...body }) => ({ url: `/courses/${id}`, method: 'PATCH', body }),
      invalidatesTags: (_r, e, { id }) => (e ? [] : [{ type: 'Courses', id }, { type: 'Courses', id: 'mine' }, 'TeacherGroup']),
    }),
    /** Передача в каталог центра копией: оригинал остаётся в «Моих курсах». */
    transferCourse: build.mutation<CourseCard, number>({
      query: id => ({ url: `/me/teacher/courses/${id}/transfer`, method: 'POST' }),
      invalidatesTags: (_r, e) => (e ? [] : [{ type: 'Courses', id: 'catalog' }]),
    }),
    /** Правка программы (модули, уроки, материалы). Ответ — вся страница курса; кэш страницы обновляется повторным GET. */
    editProgram: build.mutation<CourseResponse, { id: number; method: 'POST' | 'PUT' | 'PATCH' | 'DELETE'; path: string; body?: object }>({
      query: ({ id, method, path, body }) => ({ url: `/courses/${id}/${path}`, method, body }),
      invalidatesTags: (_r, e, { id }) => (e ? [] : [{ type: 'Courses', id }, { type: 'Courses', id: 'mine' }]),
    }),
    groupMaterials: build.query<GroupMaterials, number>({
      query: id => `/me/teacher/groups/${id}/materials`,
      providesTags: (_r, _e, id) => [{ type: 'GroupMaterials', id }],
    }),
    groupMaterial: build.query<GroupMaterialDetail, { groupId: number; id: number }>({
      query: ({ groupId, id }) => `/me/teacher/groups/${groupId}/materials/${id}`,
      providesTags: (_r, _e, { groupId }) => [{ type: 'GroupMaterials', id: groupId }],
    }),
    setMaterialVisibility: build.mutation<GroupMaterialDetail, { groupId: number; id: number } & VisibilityRequest>({
      query: ({ groupId, id, ...body }) => ({ url: `/me/teacher/groups/${groupId}/materials/${id}/visibility`, method: 'PUT', body }),
      invalidatesTags: (_r, e, { groupId }) => (e ? [] : [{ type: 'GroupMaterials', id: groupId }]),
    }),
    remindMaterial: build.mutation<{ sent: number }, { groupId: number; id: number }>({
      query: ({ groupId, id }) => ({ url: `/me/teacher/groups/${groupId}/materials/${id}/remind`, method: 'POST' }),
    }),
    /** Загрузка файла материала (BR-065): до 20 МБ, в квоте хранилища центра. */
    requestMaterialUpload: build.mutation<{ fileId: number; uploadUrl: string }, { name: string; contentType: string; sizeBytes: number }>({
      query: body => ({ url: '/me/teacher/files', method: 'POST', body }),
    }),
    confirmMaterialUpload: build.mutation<unknown, number>({
      query: id => ({ url: `/me/teacher/files/${id}/confirm`, method: 'POST' }),
    }),
    attachCourse: build.mutation<{ ok: boolean }, { groupId: number } & AttachCourseRequest>({
      query: ({ groupId, ...body }) => ({ url: `/me/teacher/groups/${groupId}/course`, method: 'PUT', body }),
      invalidatesTags: (_r, e) => (e ? [] : ['TeacherGroup', 'Homework', 'GroupMaterials']),
    }),
    detachCourse: build.mutation<{ ok: boolean }, number>({
      query: groupId => ({ url: `/me/teacher/groups/${groupId}/course`, method: 'DELETE' }),
      invalidatesTags: (_r, e) => (e ? [] : ['TeacherGroup', 'GroupMaterials']),
    }),
    salaryAccruals: build.query<SalaryAccrualsResponse, string>({
      query: period => ({ url: '/me/teacher/salary/accruals', params: { period } }),
      providesTags: ['Salary'],
    }),
    /** Свои схемы выплат в центре — только просмотр (CTR-PAY-010). */
    salarySchemes: build.query<TeacherScheme[], void>({
      query: () => '/me/teacher/salary/schemes',
      transformResponse: (r: { items: TeacherScheme[] | null }) => r.items ?? [],
      providesTags: ['Salary'],
    }),
    /** Прогноз текущего месяца (BR-064). */
    salaryForecast: build.query<SalaryForecast, void>({
      query: () => '/me/teacher/salary/forecast',
      providesTags: ['Salary'],
    }),
    /** Статусы и суммы месяцев за период «YYYY-MM»…«YYYY-MM» включительно. */
    salaryMonths: build.query<SalaryMonth[], { from: string; to: string }>({
      query: params => ({ url: '/me/teacher/salary/months', params }),
      transformResponse: (r: { items: SalaryMonth[] | null }) => r.items ?? [],
      providesTags: ['Salary'],
    }),
    salaryPayouts: build.query<SalaryPayout[], void>({
      query: () => '/me/teacher/salary/payouts',
      transformResponse: (r: SalaryPayout[] | null) => r ?? [],
      providesTags: ['Salary'],
    }),
    incomeCertificate: build.query<IncomeCertificate, { from: string; to: string }>({
      query: params => ({ url: '/me/teacher/income-certificate', params }),
      providesTags: ['Salary'],
    }),
    payoutMethod: build.query<PayoutMethod, void>({
      query: () => '/me/teacher/payout-method',
      providesTags: [{ type: 'Salary', id: 'method' }],
    }),
    /** Полные реквизиты уходят на сервер один раз и обратно не возвращаются — в ответе только маска (BR-054). */
    setPayoutMethod: build.mutation<PayoutMethod, PayoutMethodRequest>({
      query: body => ({ url: '/me/teacher/payout-method', method: 'PUT', body }),
      invalidatesTags: (_r, e) => (e ? [] : [{ type: 'Salary', id: 'method' }]),
    }),
    teacherRatings: build.query<TeacherRatings, void>({
      query: () => '/me/teacher/ratings',
    }),
    /** Справка о выплатах в PDF: файл скачивается с токеном (обычная ссылка без заголовка Authorization не откроется).
        Blob в стор не кладём — сразу отдаём браузеру как загрузку. from/to — «YYYY-MM-DD». */
    downloadStatement: build.mutation<null, { from: string; to: string }>({
      queryFn: async (params, _api, _extra, baseQuery) => {
        const r = await baseQuery({
          url: '/me/teacher/salary/statement.pdf',
          params,
          cache: 'no-store',
          responseHandler: res => (res.ok ? res.blob() : res.json()),
        })
        if (r.error) return { error: r.error as ApiError }
        const url = URL.createObjectURL(r.data as Blob)
        const a = document.createElement('a')
        a.href = url
        a.download = `statement-${params.from}-${params.to}.pdf`
        document.body.append(a)
        a.click()
        a.remove()
        window.setTimeout(() => URL.revokeObjectURL(url), 10_000)
        return { data: null }
      },
    }),
    /** Слоты расписания группы за период (даты включительно). */
    groupLessons: build.query<GroupLessonsResponse, { id: number; from: string; to: string }>({
      query: ({ id, from, to }) => ({ url: `/me/teacher/groups/${id}/lessons`, params: { from, to } }),
      providesTags: ['TeacherSchedule'],
    }),
    pointBudget: build.query<PointBudget, number>({
      query: id => `/me/teacher/groups/${id}/point-budget`,
      providesTags: (_r, _e, id) => [{ type: 'PointBudget', id }],
    }),
    /** Начисление одному ученику. Ключ идемпотентности — свой на каждого ученика: повтор не начислит дважды. */
    grantPoints: build.mutation<GrantPointsResult, { groupId: number; idempotencyKey: string } & GrantPointsRequest>({
      query: ({ groupId, idempotencyKey, ...body }) => ({
        url: `/me/teacher/groups/${groupId}/points`,
        method: 'POST',
        body,
        headers: idempotencyHeader(idempotencyKey),
      }),
      // баллы ученика в составе, в карточке и история бюджета
      invalidatesTags: (_r, e, a) => (e ? [] : [{ type: 'TeacherGroup', id: a.groupId }, { type: 'PointGrants', id: a.groupId }, { type: 'TeacherStudent', id: a.studentId }]),
    }),
    groupTests: build.query<TeacherTestItem[], number>({
      query: id => `/me/teacher/groups/${id}/tests`,
      transformResponse: (r: { items: TeacherTestItem[] | null }) => r.items ?? [],
      providesTags: (_r, _e, id) => [{ type: 'TeacherTests', id: `group-${id}` }],
    }),
    teacherTest: build.query<TeacherTest, number>({
      query: id => `/me/teacher/tests/${id}`,
      providesTags: (_r, _e, id) => [{ type: 'TeacherTests', id }],
    }),
    testResults: build.query<TestResult[], number>({
      query: id => `/me/teacher/tests/${id}/results`,
      transformResponse: (r: { items: TestResult[] | null }) => r.items ?? [],
      providesTags: (_r, _e, id) => [{ type: 'TeacherTests', id: `results-${id}` }],
    }),
    createTest: build.mutation<TeacherTest, CreateTestRequest>({
      query: body => ({ url: '/me/teacher/tests', method: 'POST', body }),
      invalidatesTags: (_r, e, { groupId }) => (e ? [] : [{ type: 'TeacherTests', id: `group-${groupId}` }]),
    }),
    /** Выдача теста курса группе копией (BR-066); пустой банк — 409. */
    issueCourseTest: build.mutation<TeacherTest, IssueCourseTestRequest>({
      query: ({ groupId, ...body }) => ({ url: `/me/teacher/groups/${groupId}/tests/from-course`, method: 'POST', body }),
      invalidatesTags: (_r, e, { groupId }) => (e ? [] : [{ type: 'TeacherTests', id: `group-${groupId}` }]),
    }),
    /** Настройки выдачи (BR-048): вопросы и набор не меняются. */
    updateTestSettings: build.mutation<TeacherTest, { id: number; groupId: number | null; deadline: string | null } & TestSettings>({
      query: ({ id, deadline, opensAt, maxAttempts, passPct }) => ({ url: `/me/teacher/tests/${id}/settings`, method: 'PATCH', body: { deadline, opensAt, maxAttempts, passPct } }),
      invalidatesTags: (_r, e, { id, groupId }) =>
        e ? [] : [{ type: 'TeacherTests', id }, { type: 'TeacherTests', id: `results-${id}` }, { type: 'TeacherTests', id: `group-${groupId}` }],
    }),
    groupHomeworks: build.query<HomeworkPage, { id: number; page: number }>({
      query: ({ id, page }) => ({ url: `/me/teacher/groups/${id}/homeworks`, params: { page, pageSize: 10 } }),
      providesTags: ['Homework'],
    }),
    /** Все задания группы одной выдачей (до 100) — для страницы проверки: отдельного GET задания у сервера нет. */
    groupHomeworksAll: build.query<TeacherHomework[], number>({
      query: id => ({ url: `/me/teacher/groups/${id}/homeworks`, params: { page: 1, pageSize: 100 } }),
      transformResponse: (r: HomeworkPage) => r.items ?? [],
      providesTags: ['Homework'],
    }),
    createHomework: build.mutation<TeacherHomework, { groupId: number } & CreateHomeworkRequest>({
      query: ({ groupId, ...body }) => ({ url: `/me/teacher/groups/${groupId}/homeworks`, method: 'POST', body }),
      invalidatesTags: (_r, e) => (e ? [] : ['Homework']),
    }),
    /** Сдачи задания: весь состав группы, у несдавших status not_submitted. */
    homeworkSubmissions: build.query<HomeworkSubmission[], number>({
      query: hid => `/me/teacher/homeworks/${hid}/submissions`,
      transformResponse: (r: { items: HomeworkSubmission[] | null }) => r.items ?? [],
      providesTags: (_r, _e, hid) => [{ type: 'Homework', id: `subs-${hid}` }],
    }),
    reviewSubmission: build.mutation<HomeworkSubmission, { hid: number; studentId: number } & ReviewRequest>({
      query: ({ hid, studentId, ...body }) => ({ url: `/me/teacher/homeworks/${hid}/submissions/${studentId}/review`, method: 'POST', body }),
      invalidatesTags: (_r, e, { hid }) => (e ? [] : [{ type: 'Homework', id: `subs-${hid}` }]),
    }),
    /** Временная ссылка на файл сдачи своего задания. Не кэшируется: ссылка живёт недолго. */
    homeworkFileUrl: build.mutation<{ url: string }, { hid: number; fid: number }>({
      query: ({ hid, fid }) => `/me/teacher/homeworks/${hid}/files/${fid}`,
    }),
    /** История урока; 404 — ещё не опубликована (возвращается как null). */
    lessonStory: build.query<LessonStory | null, number>({
      queryFn: async (id, _api, _extra, baseQuery) => {
        const r = await baseQuery(`/me/teacher/lessons/${id}/story`)
        if (r.error) return (r.error as { status?: number }).status === 404 ? { data: null } : { error: r.error }
        return { data: r.data as LessonStory }
      },
      providesTags: (_r, _e, id) => [{ type: 'TeacherLesson', id: `story-${id}` }],
    }),
    saveLessonStory: build.mutation<LessonStory, { id: number; text: string }>({
      query: ({ id, text }) => ({ url: `/me/teacher/lessons/${id}/story`, method: 'PUT', body: { text } }),
      invalidatesTags: (_r, e, { id }) => (e ? [] : [{ type: 'TeacherLesson', id: `story-${id}` }]),
    }),
    groupAchievements: build.query<GroupAchievement[], { id: number; period: string }>({
      query: ({ id, period }) => ({ url: `/me/teacher/groups/${id}/achievements`, params: period ? { period } : undefined }),
      transformResponse: (r: { items: GroupAchievement[] | null }) => r.items ?? [],
    }),
  }),
})

export const {
  useTeacherScheduleQuery,
  useTeacherGroupsQuery,
  useTeacherGroupQuery,
  useGroupMaterialsQuery,
  useGroupMaterialQuery,
  useSetMaterialVisibilityMutation,
  useRemindMaterialMutation,
  useRequestMaterialUploadMutation,
  useConfirmMaterialUploadMutation,
  useTeacherLessonQuery,
  useTeacherStudentQuery,
  useGroupPointGrantsQuery,
  useStartLessonMutation,
  useStartSlotMutation,
  useFinishLessonMutation,
  useSaveAttendanceMutation,
  useSaveTopicMutation,
  useCourseQuery,
  useSalaryAccrualsQuery,
  useSalaryMonthsQuery,
  useSalarySchemesQuery,
  useSalaryForecastQuery,
  useGroupHomeworksAllQuery,
  useLessonStoryQuery,
  useSaveLessonStoryMutation,
  useMyCoursesQuery,
  useCenterCatalogQuery,
  useCreateCourseMutation,
  useUpdateCourseMutation,
  useTransferCourseMutation,
  useEditProgramMutation,
  useAttachCourseMutation,
  useDetachCourseMutation,
  useCreateHomeworkMutation,
  useHomeworkSubmissionsQuery,
  useReviewSubmissionMutation,
  useHomeworkFileUrlMutation,
  useSalaryPayoutsQuery,
  useIncomeCertificateQuery,
  usePayoutMethodQuery,
  useSetPayoutMethodMutation,
  useTeacherRatingsQuery,
  useDownloadStatementMutation,
  useGroupLessonsQuery,
  usePointBudgetQuery,
  useGrantPointsMutation,
  useGroupTestsQuery,
  useTeacherTestQuery,
  useTestResultsQuery,
  useCreateTestMutation,
  useIssueCourseTestMutation,
  useUpdateTestSettingsMutation,
  useGroupHomeworksQuery,
  useGroupAchievementsQuery,
} = teacherApi
