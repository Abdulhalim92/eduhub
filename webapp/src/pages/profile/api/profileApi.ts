/* Профиль, фото ребёнка и входящие приглашения. Свой профиль — только при входе по номеру телефона (иначе 403). */
import { baseApi } from '@/api/baseApi'
import type { ChildProfile, Invite, MyProfile, Upload } from './types'

type UploadRequest = { contentType: string; sizeBytes: number }

export const profileApi = baseApi.injectEndpoints({
  endpoints: build => ({
    myProfile: build.query<MyProfile, void>({
      query: () => '/me/profile',
      providesTags: ['Profile'],
    }),
    updateProfile: build.mutation<MyProfile, { displayName?: string; language?: string }>({
      query: body => ({ url: '/me/profile', method: 'PATCH', body }),
      invalidatesTags: (_r, e) => (e ? [] : ['Profile', 'Me']),
    }),
    requestAvatar: build.mutation<Upload, UploadRequest>({
      query: body => ({ url: '/me/profile/avatar', method: 'POST', body }),
    }),
    confirmAvatar: build.mutation<MyProfile, number>({
      query: fid => ({ url: `/me/profile/avatar/${fid}/confirm`, method: 'POST' }),
      invalidatesTags: (_r, e) => (e ? [] : ['Profile']),
    }),
    deleteAvatar: build.mutation<MyProfile, void>({
      query: () => ({ url: '/me/profile/avatar', method: 'DELETE' }),
      invalidatesTags: (_r, e) => (e ? [] : ['Profile']),
    }),
    /** Код приходит на новый номер; до подтверждения вход идёт по старому. */
    /** Смена своего пароля сотрудником с выданным логином; у входа по коду сервер отвечает 409. Неверный текущий пароль —
        401 (как у POST /auth/staff/password): это не конец сессии, поэтому keepSession. */
    changeOwnPassword: build.mutation<{ ok: boolean }, { currentPassword: string; newPassword: string }>({
      query: body => ({ url: '/me/profile/password', method: 'POST', body }),
      extraOptions: { keepSession: true },
    }),
    requestPhone: build.mutation<{ sent: boolean }, string>({
      query: newPhone => ({ url: '/me/profile/phone', method: 'POST', body: { newPhone } }),
    }),
    /** Неверный код — 401 «Неверный код»: это не конец сессии, поэтому keepSession. */
    confirmPhone: build.mutation<MyProfile, string>({
      query: code => ({ url: '/me/profile/phone/confirm', method: 'POST', body: { code } }),
      extraOptions: { keepSession: true },
      invalidatesTags: (_r, e) => (e ? [] : ['Profile', 'Me']),
    }),

    childProfile: build.query<ChildProfile, number>({
      query: sid => `/me/children/${sid}/profile`,
      providesTags: (_r, _e, sid) => [{ type: 'ChildProfile', id: sid }],
    }),
    updateChildProfile: build.mutation<ChildProfile, { sid: number; displayName: string }>({
      query: ({ sid, displayName }) => ({ url: `/me/children/${sid}/profile`, method: 'PATCH', body: { displayName } }),
      invalidatesTags: (_r, e, { sid }) => (e ? [] : [{ type: 'ChildProfile', id: sid }]),
    }),
    requestChildPhoto: build.mutation<Upload, UploadRequest & { sid: number }>({
      query: ({ sid, ...body }) => ({ url: `/me/children/${sid}/photo`, method: 'POST', body }),
    }),
    confirmChildPhoto: build.mutation<ChildProfile, { sid: number; fid: number }>({
      query: ({ sid, fid }) => ({ url: `/me/children/${sid}/photo/${fid}/confirm`, method: 'POST' }),
      invalidatesTags: (_r, e, { sid }) => (e ? [] : [{ type: 'ChildProfile', id: sid }]),
    }),

    myInvites: build.query<Invite[], void>({
      query: () => '/me/invites',
      transformResponse: (r: { items: Invite[] | null }) => r.items ?? [],
      providesTags: ['Invites'],
    }),
    /** Принятое приглашение добавляет членство: список центров и ролей (/me) обновляется. */
    acceptInvite: build.mutation<Invite, number>({
      query: id => ({ url: `/me/invites/${id}/accept`, method: 'POST' }),
      invalidatesTags: ['Invites', 'Me'],
    }),
    declineInvite: build.mutation<{ status: string }, number>({
      query: id => ({ url: `/me/invites/${id}/decline`, method: 'POST' }),
      invalidatesTags: ['Invites'],
    }),
  }),
})

export const {
  useChangeOwnPasswordMutation,
  useMyProfileQuery,
  useUpdateProfileMutation,
  useRequestAvatarMutation,
  useConfirmAvatarMutation,
  useDeleteAvatarMutation,
  useRequestPhoneMutation,
  useConfirmPhoneMutation,
  useChildProfileQuery,
  useUpdateChildProfileMutation,
  useRequestChildPhotoMutation,
  useConfirmChildPhotoMutation,
  useMyInvitesQuery,
  useAcceptInviteMutation,
  useDeclineInviteMutation,
} = profileApi
