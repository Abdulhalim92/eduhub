/* Кабинет ученика (LRN-PRN-030, LRN-PRN-040): расписание, материалы, тесты, баллы, долг и квитанции, оплата месяца баллами, оценка уроков.
   Сервер берёт ученика и центр из токена; заблокированному ученику отвечает FORBIDDEN «Доступ закрыт». */
import { baseApi } from '@/api/baseApi'
import type {
  Charge,
  FinanceResponse,
  MaterialsResponse,
  NpsRequest,
  PayPointsRequest,
  PointsResponse,
  ScheduleResponse,
  SubmitResult,
  TestDetail,
  TestListItem,
} from './types'

export const studentApi = baseApi.injectEndpoints({
  endpoints: build => ({
    /** Даты — YYYY-MM-DD включительно; без дат сервер отдаёт месяц от сегодня. */
    mySchedule: build.query<ScheduleResponse, { from: string; to: string }>({
      query: params => ({ url: '/me/schedule', params }),
    }),
    myMaterials: build.query<MaterialsResponse, void>({
      query: () => '/me/materials',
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
    submitTest: build.mutation<SubmitResult, { id: number; answers: number[] }>({
      query: ({ id, answers }) => ({ url: `/me/tests/${id}/submit`, method: 'POST', body: { answers } }),
      invalidatesTags: (_r, e, { id }) => (e ? [] : ['Tests', { type: 'Tests', id }]),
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
    payWithPoints: build.mutation<unknown, PayPointsRequest>({
      query: body => ({ url: '/me/charges/pay-points', method: 'POST', body }),
      invalidatesTags: (_r, e) => (e ? [] : ['Charges', 'Points', 'Finance']),
    }),
    /** Ежемесячная оценка уроков; повтор в том же месяце — CONFLICT. */
    sendNps: build.mutation<unknown, NpsRequest>({
      query: body => ({ url: '/me/nps', method: 'POST', body }),
    }),
  }),
})

export const {
  useMyScheduleQuery,
  useMyMaterialsQuery,
  useMyTestsQuery,
  useMyTestQuery,
  useSubmitTestMutation,
  useMyPointsQuery,
  useMyFinanceQuery,
  useMyChargesQuery,
  usePayWithPointsMutation,
  useSendNpsMutation,
} = studentApi
