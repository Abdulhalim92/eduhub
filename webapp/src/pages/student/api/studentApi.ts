/* Кабинет ученика (LRN-PRN-030): расписание, материалы, тесты, баллы, долг и квитанции, оплата месяца баллами.
   Сервер берёт ученика и центр из токена; заблокированному ученику отвечает FORBIDDEN «Доступ закрыт». */
import { baseApi } from '@/api/baseApi'
import { idempotencyHeader } from '@/lib/idempotency'
import type { Charge, FinanceResponse, PayPointsRequest, PointsResponse, ScheduleResponse } from '@/pages/learner/types'
import type { HomeworkListArgs, LearnerHomeworkPage, MySubmission } from '@/pages/learner/homework/types'
import type { RewardCatalog, RewardOrder } from '@/pages/learner/rewards/types'
import type { RateRequest, Rating } from '@/pages/learner/ratings/types'
import type { Reaction, StoriesPage, Story } from '@/pages/learner/stories/types'
import type { MyAchievement } from '@/pages/learner/achievements/AchievementsCard'
import type { MaterialDetail, MaterialsResponse, SubmitAnswer, SubmitResult, TestAttempt, TestDetail, TestListItem } from './types'

export const studentApi = baseApi.injectEndpoints({
  endpoints: build => ({
    /** Даты — YYYY-MM-DD включительно; без дат сервер отдаёт месяц от сегодня. */
    mySchedule: build.query<ScheduleResponse, { from: string; to: string }>({
      query: params => ({ url: '/me/schedule', params }),
    }),
    myMaterials: build.query<MaterialsResponse, void>({
      query: () => '/me/materials',
    }),
    /** Открытие материала: сервер запоминает первое открытие (BR-065). */
    myMaterial: build.query<MaterialDetail, number>({
      query: id => `/me/materials/${id}`,
      keepUnusedDataFor: 0,
    }),
    myTests: build.query<TestListItem[], void>({
      query: () => '/me/tests',
      transformResponse: (r: TestListItem[] | null) => r ?? [],
      providesTags: ['Tests'],
    }),
    myTest: build.query<TestDetail, number>({
      query: id => `/me/tests/${id}`,
      providesTags: (_r, _e, id) => [{ type: 'Tests', id }],
    }),
    /** Задания группы с моей сдачей: фильтр show (all, todo, review, done), порядок и счётчики — на сервере, по 10. */
    myHomeworks: build.query<LearnerHomeworkPage, HomeworkListArgs>({
      query: ({ show, page }) => ({ url: '/me/homeworks', params: { show, page, pageSize: 10 } }),
      transformResponse: (r: LearnerHomeworkPage) => ({ ...r, items: r.items ?? [] }),
      providesTags: ['MyHomework'],
    }),
    /** Временная ссылка на файл своей сдачи (BR-058). */
    myHomeworkFileUrl: build.mutation<{ url: string }, { hid: number; fid: number }>({
      query: ({ hid, fid }) => `/me/homeworks/${hid}/files/${fid}`,
    }),
    /** Сдача (BR-047): до проверки можно сдать заново — учитывается последняя. 409 (срок, проверено) тоже обновляет список. */
    submitHomework: build.mutation<MySubmission, { id: number; text: string; fileIds: number[] }>({
      query: ({ id, ...body }) => ({ url: `/me/homeworks/${id}/submit`, method: 'POST', body }),
      invalidatesTags: (_r, e) => (e && (e as { status?: number }).status !== 409 ? [] : ['MyHomework']),
    }),
    /** Запрос загрузки файла сдачи: id файла и предподписанная ссылка на PUT (живёт 15 минут). */
    requestUpload: build.mutation<{ fileId: number; uploadUrl: string }, { name: string; contentType: string; sizeBytes: number }>({
      query: body => ({ url: '/me/files', method: 'POST', body: { kind: 'homework', ...body } }),
    }),
    confirmUpload: build.mutation<unknown, number>({
      query: fid => ({ url: `/me/files/${fid}/confirm`, method: 'POST' }),
    }),
    /** Начало попытки (BR-048): незавершённая продолжается с теми же вопросами; попыток нет или срок прошёл — 409. */
    startAttempt: build.mutation<TestAttempt, number>({
      query: id => ({ url: `/me/tests/${id}/attempts`, method: 'POST' }),
      invalidatesTags: (_r, e, id) => (e && (e as { status?: number }).status !== 409 ? [] : [{ type: 'Tests', id }]),
    }),
    submitTest: build.mutation<SubmitResult, { id: number; attemptId: number | null; answers: SubmitAnswer[] }>({
      query: ({ id, attemptId, answers }) => ({ url: `/me/tests/${id}/submit`, method: 'POST', body: attemptId ? { attemptId, answers } : { answers } }),
      // 409 (уже сдан, срок прошёл) тоже обновляет тест: экран покажет сданный результат вместо формы
      invalidatesTags: (_r, e, { id }) => (e && (e as { status?: number }).status !== 409 ? [] : ['Tests', { type: 'Tests', id }]),
    }),
    myPoints: build.query<PointsResponse, void>({
      query: () => '/me/points',
      providesTags: ['Points'],
    }),
    myFinance: build.query<FinanceResponse, void>({
      query: () => '/me/finance',
      providesTags: ['Finance'],
    }),
    myCharges: build.query<Charge[], void>({
      query: () => '/me/charges',
      transformResponse: (r: Charge[] | null) => r ?? [],
      providesTags: ['Charges'],
    }),
    /** Оплата месяца своими баллами. Ученик деньгами не платит (BR-036): платёж вносит центр. */
    myRewards: build.query<RewardCatalog, void>({
      query: () => '/me/rewards',
      transformResponse: (r: RewardCatalog) => ({ ...r, items: r.items ?? [] }),
      providesTags: ['Rewards'],
    }),
    myRewardOrders: build.query<RewardOrder[], void>({
      query: () => '/me/reward-orders',
      transformResponse: (r: { items: RewardOrder[] | null }) => r.items ?? [],
      providesTags: ['RewardOrders'],
    }),
    /** Обмен баллов на награду (BR-055). Повтор с тем же Idempotency-Key возвращает прежний заказ и не списывает баллы дважды. */
    redeemReward: build.mutation<RewardOrder, { rid: number; idempotencyKey: string }>({
      query: ({ rid, idempotencyKey }) => ({ url: `/me/rewards/${rid}/redeem`, method: 'POST', headers: idempotencyHeader(idempotencyKey) }),
      invalidatesTags: (_r, e) => (e && (e as { status?: number }).status !== 409 ? [] : ['Rewards', 'RewardOrders', 'Points']),
    }),
    myRatings: build.query<Rating[], void>({
      query: () => '/me/ratings',
      transformResponse: (r: { items: Rating[] | null }) => r.items ?? [],
      providesTags: ['Ratings'],
    }),
    /** Оценка один раз на объект (BR-051): повтор — 409 «Вы уже оценили»; список обновляется и после 409. */
    rate: build.mutation<Rating, RateRequest>({
      query: body => ({ url: '/me/ratings', method: 'POST', body }),
      invalidatesTags: (_r, e) => (e && (e as { status?: number }).status !== 409 ? [] : ['Ratings']),
    }),
    /** Истории уроков группы ученика, новые сверху, по 10. */
    myStories: build.query<StoriesPage, number>({
      query: page => ({ url: '/me/stories', params: { page, pageSize: 10 } }),
      transformResponse: (r: StoriesPage) => ({ ...r, items: r.items ?? [] }),
      providesTags: ['Stories'],
    }),
    /** Реакция на историю урока (одна от аккаунта): reaction — поставить или заменить, null — снять. */
    reactStory: build.mutation<Story, { storyId: number; reaction: Reaction | null }>({
      query: ({ storyId, reaction }) =>
        reaction ? { url: `/me/stories/${storyId}/reaction`, method: 'PUT', body: { reaction } } : { url: `/me/stories/${storyId}/reaction`, method: 'DELETE' },
      invalidatesTags: ['Stories'],
    }),
    /** Достижения ученика за все месяцы (BR-052). */
    myAchievements: build.query<MyAchievement[], void>({
      query: () => '/me/achievements',
      transformResponse: (r: { items: MyAchievement[] | null }) => r.items ?? [],
      providesTags: ['Achievements'],
    }),
    payWithPoints: build.mutation<unknown, PayPointsRequest & { idempotencyKey: string }>({
      query: ({ idempotencyKey, ...body }) => ({ url: '/me/charges/pay-points', method: 'POST', body, headers: idempotencyHeader(idempotencyKey) }),
      invalidatesTags: (_r, e) => (e ? [] : ['Charges', 'Points', 'Finance']),
    }),
  }),
})

export const {
  useMyScheduleQuery,
  useMyHomeworksQuery,
  useMyHomeworkFileUrlMutation,
  useSubmitHomeworkMutation,
  useRequestUploadMutation,
  useConfirmUploadMutation,
  useMyMaterialsQuery,
  useMyMaterialQuery,
  useMyTestsQuery,
  useMyTestQuery,
  useSubmitTestMutation,
  useStartAttemptMutation,
  useMyPointsQuery,
  useMyFinanceQuery,
  useMyChargesQuery,
  usePayWithPointsMutation,
  useMyRewardsQuery,
  useMyRewardOrdersQuery,
  useRedeemRewardMutation,
  useMyRatingsQuery,
  useRateMutation,
  useMyStoriesQuery,
  useReactStoryMutation,
  useMyAchievementsQuery,
} = studentApi
