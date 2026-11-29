/* Данные для входа (BR-025): владельцу центра (SYS-ACC-020), сотруднику и ученику (CTR-STF-010, CTR-USR-010).
   Пароль показывается один раз, в журнал пишется без пароля. */
import { baseApi } from '@/api/baseApi'
import type { IssuedCredentials, UserAccessTarget } from './types'

export const accessApi = baseApi.injectEndpoints({
  endpoints: build => ({
    issueAdminAccess: build.mutation<IssuedCredentials, { centerId: number; reason: string }>({
      query: ({ centerId, reason }) => ({ url: `/centers/${centerId}/admin-access`, method: 'POST', body: { reason } }),
    }),
    resetUserAccess: build.mutation<IssuedCredentials, UserAccessTarget & { login: string; reason: string }>({
      query: ({ centerId, kind, id, login, reason }) => ({ url: `/centers/${centerId}/access`, method: 'POST', body: { kind, id, login, reason } }),
      // в списках меняется «есть доступ»
      invalidatesTags: ['CenterPeople'],
    }),
  }),
})

export const { useIssueAdminAccessMutation, useResetUserAccessMutation } = accessApi
