/* Уведомления получателя (GET /me/notifications): текст на языке получателя, канал и статус доставки.
   Ответ — backend/internal/modules/notify/dto.go. Один и тот же адрес для ученика, родителя и преподавателя. */
import { baseApi } from '@/api/baseApi'

export interface Notification {
  id: number
  channel: string
  template: string
  lang: string
  body: string
  /** pending — в очереди, sent — отправлено, failed — не доставлено. */
  status: string
  eventKey: string
  createdAt: string
  sentAt?: string
}

export const notificationsApi = baseApi.injectEndpoints({
  endpoints: build => ({
    myNotifications: build.query<Notification[], void>({
      query: () => '/me/notifications',
      transformResponse: (r: Notification[] | null) => r ?? [],
    }),
  }),
})

export const { useMyNotificationsQuery } = notificationsApi
