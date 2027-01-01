/* История урока для ученика и родителя (LRN-TCH-060): ответы /me/stories и /me/children/{sid}/stories (backend/internal/modules/stories). */

export const REACTIONS = ['like', 'love', 'clap', 'smile', 'wow'] as const
export type Reaction = (typeof REACTIONS)[number]

export const EMOJI: Record<Reaction, string> = { like: '👍', love: '❤️', clap: '👏', smile: '😊', wow: '😮' }

/** История занятия группы: reactions — число каждой реакции, myReaction — реакция текущего аккаунта (пусто — нет). */
export interface Story {
  id: number
  lessonId: number
  /** YYYY-MM-DD */
  lessonDate: string
  groupId: number
  groupName: string
  teacherName: string
  text: string
  reactions: Partial<Record<Reaction, number>> | null
  myReaction: Reaction | ''
  createdAt: string
  updatedAt: string
}

export interface StoriesPage {
  items: Story[]
  total: number
  page: number
  pageSize: number
}

/** Реакция: reaction — поставить или заменить, null — снять. Ответ — история с новыми счётчиками. */
export type ReactAction = { react: (storyId: number, reaction: Reaction | null) => Promise<unknown>; busyId: number | null }
