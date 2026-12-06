import type { CenterStatus, SubscriptionState } from '@/features/centers/api/types'
import type { Course } from '@/features/course/api/types'

/** Центр в переключателе кабинета (GET /cabinet/centers). logo — путь или URL (см. lib/assets). */
export interface CabinetCenter {
  id: number
  name: string
  city: string
  owner: string
  plan: string
  status: CenterStatus
  /** Нет в ответе — подписка считается действующей. */
  subscriptionState?: SubscriptionState
  direction: string
  logo: string
}

/** Курс, полученный центром (купленная методика, BR-014). version — уроков и тестов на дату получения (BR-015). */
export interface CenterCourseAccess {
  id: number
  source: 'invoice' | 'balance' | 'bonus'
  grantedAt: string
  version: { lessons: number; tests: number }
  course: Course | null
}

/** Собственный курс центра (BR-016): виден только этому центру. */
export interface OwnCourse extends Omit<Course, 'status'> {
  status: string
}

/** GET /centers/{id}/courses — купленные методики и собственные курсы центра. */
export interface CenterCourses {
  items: CenterCourseAccess[]
  own: OwnCourse[]
}
