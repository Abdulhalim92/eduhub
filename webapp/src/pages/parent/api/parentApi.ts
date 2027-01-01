/* Кабинет родителя: дети и данные по ребёнку. В ключе каждого запроса — sid ребёнка, поэтому данные двух детей не смешиваются.
   Сервер проверяет опеку: чужой sid — 404 NOT_FOUND «Ребёнок не найден». */
import { baseApi } from '@/api/baseApi'
import type { HomeworkListArgs, LearnerHomeworkPage } from '@/pages/learner/homework/types'
import { idempotencyHeader } from '@/lib/idempotency'
import type { Charge, FinanceResponse, PayPointsRequest, PointsResponse, ScheduleResponse } from '@/pages/learner/types'
import type { RewardCatalog, RewardOrder } from '@/pages/learner/rewards/types'
import type { RateRequest, Rating } from '@/pages/learner/ratings/types'
import type { Reaction, StoriesPage, Story } from '@/pages/learner/stories/types'
import type { MyAchievement } from '@/pages/learner/achievements/AchievementsCard'
import type { Child, CreateTransfer, PaymentIntent, TransferPage } from './types'

export const parentApi = baseApi.injectEndpoints({
  endpoints: build => ({
    myChildren: build.query<Child[], void>({
      query: () => '/me/children',
      transformResponse: (r: Child[] | null) => r ?? [],
      providesTags: ['Children'],
    }),
    /** Даты — YYYY-MM-DD включительно; у проведённых занятий — отметка ребёнка (attendance). */
    childSchedule: build.query<ScheduleResponse, { sid: number; from: string; to: string }>({
      query: ({ sid, ...params }) => ({ url: `/me/children/${sid}/schedule`, params }),
    }),
    childPoints: build.query<PointsResponse, number>({
      query: sid => `/me/children/${sid}/points`,
      providesTags: (_r, _e, sid) => [{ type: 'Points', id: sid }],
    }),
    childFinance: build.query<FinanceResponse, number>({
      query: sid => `/me/children/${sid}/finance`,
      providesTags: (_r, _e, sid) => [{ type: 'Finance', id: sid }],
    }),
    /** Задания ребёнка с его сдачей: фильтр, порядок и счётчики — на сервере, по 10; только просмотр. */
    childHomeworks: build.query<LearnerHomeworkPage, HomeworkListArgs & { sid: number }>({
      query: ({ sid, show, page }) => ({ url: `/me/children/${sid}/homeworks`, params: { show, page, pageSize: 10 } }),
      transformResponse: (r: LearnerHomeworkPage) => ({ ...r, items: r.items ?? [] }),
      providesTags: (_r, _e, { sid }) => [{ type: 'MyHomework', id: sid }],
    }),
    childCharges: build.query<Charge[], number>({
      query: sid => `/me/children/${sid}/charges`,
      transformResponse: (r: Charge[] | null) => r ?? [],
      providesTags: (_r, _e, sid) => [{ type: 'Charges', id: sid }],
    }),
    /** Оплата месяца баллами ребёнка (BR-036). Повтор с тем же Idempotency-Key возвращает прежний платёж и не списывает баллы дважды. */
    childPayPoints: build.mutation<unknown, { sid: number; idempotencyKey: string } & PayPointsRequest>({
      query: ({ sid, idempotencyKey, ...body }) => ({ url: `/me/children/${sid}/pay-points`, method: 'POST', body, headers: idempotencyHeader(idempotencyKey) }),
      invalidatesTags: (_r, e, { sid }) =>
        e
          ? []
          : [
              { type: 'Charges', id: sid },
              { type: 'Points', id: sid },
              { type: 'Finance', id: sid },
            ],
    }),
    /** Онлайн-оплата начисления (CTR-FIN-060): amount — часть долга от 1 сомони до остатка, без суммы — весь остаток.
        Эквайринг не подключён или долг погашен — 409. Повтор с тем же ключом возвращает прежнее намерение. */
    childPayOnline: build.mutation<PaymentIntent, { sid: number; cid: number; amount: number; idempotencyKey: string }>({
      query: ({ sid, cid, amount, idempotencyKey }) => ({
        url: `/me/children/${sid}/charges/${cid}/pay-online`,
        method: 'POST',
        body: { amount },
        headers: idempotencyHeader(idempotencyKey),
      }),
    }),
    childPaymentIntent: build.query<PaymentIntent, { sid: number; iid: number }>({
      query: ({ sid, iid }) => `/me/children/${sid}/payment-intents/${iid}`,
    }),
    /** Заявки о переводе ребёнка, новые сверху, по 10. */
    childTransfers: build.query<TransferPage, { sid: number; page: number }>({
      query: ({ sid, page }) => ({ url: `/me/children/${sid}/transfer-requests`, params: { page, pageSize: 10 } }),
      transformResponse: (r: TransferPage) => ({ ...r, items: r.items ?? [] }),
      providesTags: (_r, _e, { sid }) => [{ type: 'Transfers', id: sid }],
    }),
    /** Заявка о переводе (BR-053, BR-033): номер транзакции, уже внесённый в центре, — TX_DUPLICATE. */
    childCreateTransfer: build.mutation<unknown, { sid: number; idempotencyKey: string } & CreateTransfer>({
      query: ({ sid, idempotencyKey, ...body }) => ({ url: `/me/children/${sid}/transfer-requests`, method: 'POST', body, headers: idempotencyHeader(idempotencyKey) }),
      invalidatesTags: (_r, e, { sid }) => (e ? [] : [{ type: 'Transfers', id: sid }]),
    }),
    /** Отзыв заявки до решения центра; по заявке уже принято решение — 409. */
    childWithdrawTransfer: build.mutation<unknown, { sid: number; rid: number }>({
      query: ({ sid, rid }) => ({ url: `/me/children/${sid}/transfer-requests/${rid}/withdraw`, method: 'POST' }),
      invalidatesTags: (_r, _e, { sid }) => [{ type: 'Transfers', id: sid }],
    }),
    childRewards: build.query<RewardCatalog, number>({
      query: sid => `/me/children/${sid}/rewards`,
      transformResponse: (r: RewardCatalog) => ({ ...r, items: r.items ?? [] }),
      providesTags: (_r, _e, sid) => [{ type: 'Rewards', id: sid }],
    }),
    childRewardOrders: build.query<RewardOrder[], number>({
      query: sid => `/me/children/${sid}/reward-orders`,
      transformResponse: (r: { items: RewardOrder[] | null }) => r.items ?? [],
      providesTags: (_r, _e, sid) => [{ type: 'RewardOrders', id: sid }],
    }),
    /** Обмен баллов ребёнка на награду (BR-055); повтор с тем же ключом не списывает баллы дважды. */
    childRedeemReward: build.mutation<RewardOrder, { sid: number; rid: number; idempotencyKey: string }>({
      query: ({ sid, rid, idempotencyKey }) => ({ url: `/me/children/${sid}/rewards/${rid}/redeem`, method: 'POST', headers: idempotencyHeader(idempotencyKey) }),
      invalidatesTags: (_r, e, { sid }) =>
        e && (e as { status?: number }).status !== 409
          ? []
          : [
              { type: 'Rewards', id: sid },
              { type: 'RewardOrders', id: sid },
              { type: 'Points', id: sid },
            ],
    }),
    childRatings: build.query<Rating[], number>({
      query: sid => `/me/children/${sid}/ratings`,
      transformResponse: (r: { items: Rating[] | null }) => r.items ?? [],
      providesTags: (_r, _e, sid) => [{ type: 'Ratings', id: sid }],
    }),
    /** Оценка родителя за ребёнка (BR-051): один раз на объект; повтор — 409 «Вы уже оценили». */
    childRate: build.mutation<Rating, { sid: number } & RateRequest>({
      query: ({ sid, ...body }) => ({ url: `/me/children/${sid}/ratings`, method: 'POST', body }),
      invalidatesTags: (_r, e, { sid }) => (e && (e as { status?: number }).status !== 409 ? [] : [{ type: 'Ratings', id: sid }]),
    }),
    /** Истории уроков группы ребёнка, новые сверху, по 10. */
    childStories: build.query<StoriesPage, { sid: number; page: number }>({
      query: ({ sid, page }) => ({ url: `/me/children/${sid}/stories`, params: { page, pageSize: 10 } }),
      transformResponse: (r: StoriesPage) => ({ ...r, items: r.items ?? [] }),
      providesTags: ['Stories'],
    }),
    /** Реакция родителя на историю (одна от аккаунта, общая для всех его детей в этой группе). */
    parentReactStory: build.mutation<Story, { storyId: number; reaction: Reaction | null }>({
      query: ({ storyId, reaction }) =>
        reaction ? { url: `/me/stories/${storyId}/reaction`, method: 'PUT', body: { reaction } } : { url: `/me/stories/${storyId}/reaction`, method: 'DELETE' },
      invalidatesTags: ['Stories'],
    }),
    /** Достижения ребёнка за все месяцы (BR-052). */
    childAchievements: build.query<MyAchievement[], number>({
      query: sid => `/me/children/${sid}/achievements`,
      transformResponse: (r: { items: MyAchievement[] | null }) => r.items ?? [],
      providesTags: (_r, _e, sid) => [{ type: 'Achievements', id: sid }],
    }),
  }),
})

export const {
  useMyChildrenQuery, useChildScheduleQuery, useChildPointsQuery, useChildFinanceQuery, useChildChargesQuery, useChildPayPointsMutation, useChildHomeworksQuery,
  useChildPayOnlineMutation,
  useChildPaymentIntentQuery,
  useChildTransfersQuery,
  useChildCreateTransferMutation,
  useChildWithdrawTransferMutation,
  useChildRewardsQuery,
  useChildRewardOrdersQuery,
  useChildRedeemRewardMutation,
  useChildRatingsQuery,
  useChildRateMutation,
  useChildStoriesQuery,
  useParentReactStoryMutation,
  useChildAchievementsQuery,
} = parentApi
