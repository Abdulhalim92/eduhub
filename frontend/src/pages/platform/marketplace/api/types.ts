/* «Магазин методик» (PLT-MKT-010…050): каталог курсов платформы. Ответ сервера — backend/internal/modules/marketplace/dto.go. */

export type { Course, CourseStatus } from '@/features/course/api/types'
import type { Course, CourseStatus } from '@/features/course/api/types'

export interface CoursesQuery {
  q: string
  direction: string
  status: 'all' | CourseStatus
}

/** GET /marketplace/courses — собственные курсы центров в каталог не входят (BR-016). */
export interface CoursesListResponse {
  items: Course[]
  total: number
  directions: string[]
  meta: { published: number; draft: number; buyers: number; revenue: number; requests: number }
}

/** POST /marketplace/courses — черновик; VALIDATION с fields: title, direction, price. */
export interface CreateCoursePayload {
  title: string
  direction: string
  price: number | null
}
