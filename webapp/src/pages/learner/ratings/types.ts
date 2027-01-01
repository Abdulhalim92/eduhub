/* Оценки ученика и родителя (LRN-PRN-040, BR-051): ответы /me/ratings и /me/children/{sid}/ratings (backend/internal/modules/feedback). */

export type RatingKind = 'lesson' | 'course' | 'center'

/** Оценка автора: один раз на объект, не меняется и не удаляется. */
export interface Rating {
  id: number
  studentId: number
  objectKind: RatingKind | string
  objectId: number
  stars: number
  comment: string
  createdAt: string
}

export interface RateRequest {
  objectKind: RatingKind
  objectId: number
  stars: number
  comment: string
}

/** Отправка оценки и её состояние: свой кабинет ученика или ребёнок родителя. */
export type RateAction = { rate: (req: RateRequest) => Promise<unknown>; busy: boolean }

/** Объект оценки для диалога: вид, id и подпись («Центр Перспектива», «занятие 5 января»). */
export type RateTarget = { kind: RatingKind; id: number; title: string }

export const COMMENT_MAX = 1000

/** Оценка автора по объекту или undefined. */
export const ratingOf = (list: Rating[] | undefined, kind: RatingKind, id: number) => list?.find(r => r.objectKind === kind && r.objectId === id)
