/* Чат для всех ролей Web-приложения: список диалогов и счётчик непрочитанных обновляются опросом (push-канала нет),
   сообщения — выборками before/after, отправка — с Idempotency-Key (повтор не создаёт второе сообщение). */
import { baseApi } from '@/api/baseApi'
import type { ChatMessage, Contact, Dialog, MessagesArgs, MessagesPage } from './types'

export const chatApi = baseApi.injectEndpoints({
  endpoints: build => ({
    contacts: build.query<Contact[], void>({
      query: () => '/me/contacts',
      transformResponse: (r: { items: Contact[] | null }) => r.items ?? [],
    }),
    dialogs: build.query<Dialog[], void>({
      query: () => '/me/chats',
      transformResponse: (r: { items: Dialog[] | null }) => r.items ?? [],
      providesTags: [{ type: 'Chats', id: 'list' }],
    }),
    unread: build.query<number, void>({
      query: () => '/me/chats/unread',
      transformResponse: (r: { total: number }) => r.total,
      providesTags: [{ type: 'Chats', id: 'unread' }],
    }),
    openDialog: build.mutation<Dialog, number>({
      query: accountId => ({ url: '/me/chats', method: 'POST', body: { accountId } }),
      invalidatesTags: (_r, e) => (e ? [] : [{ type: 'Chats', id: 'list' }]),
    }),
    /** Выборка сообщений: без курсора — последние; before — старше id; after — новее id. Не кэшируется. */
    messages: build.query<MessagesPage, MessagesArgs>({
      query: ({ did, before, after }) => ({ url: `/me/chats/${did}/messages`, params: { ...(before ? { before } : {}), ...(after ? { after } : {}) } }),
      keepUnusedDataFor: 0,
    }),
    send: build.mutation<ChatMessage, { did: number; text: string; key: string }>({
      query: ({ did, text, key }) => ({ url: `/me/chats/${did}/messages`, method: 'POST', body: { text }, headers: { 'Idempotency-Key': key } }),
      invalidatesTags: (_r, e) => (e ? [] : [{ type: 'Chats', id: 'list' }]),
    }),
    markRead: build.mutation<{ ok: boolean }, number>({
      query: did => ({ url: `/me/chats/${did}/read`, method: 'POST' }),
      invalidatesTags: (_r, e) => (e ? [] : [{ type: 'Chats', id: 'list' }, { type: 'Chats', id: 'unread' }]),
    }),
  }),
})

export const { useContactsQuery, useLazyContactsQuery, useDialogsQuery, useUnreadQuery, useOpenDialogMutation, useLazyMessagesQuery, useSendMutation, useMarkReadMutation } = chatApi
