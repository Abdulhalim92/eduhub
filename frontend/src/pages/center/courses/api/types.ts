/* «Материалы и тесты» кабинета центра (PLT-MKT-060, PLT-MKT-090, PLT-MKT-100). Ответы сервера — backend/internal/modules/marketplace (cabinet.go, dto.go). */
import type { Course } from '@/features/course/api/types'

/** Курс каталога платформы для центра: available — можно подать заявку, requested / invoiced — заявка открыта, owned — уже есть. */
export interface CatalogCourse extends Course {
  state: 'available' | 'requested' | 'invoiced' | 'owned'
  requestId: number | null
}

export type CenterRequestStatus = 'new' | 'invoiced' | 'fulfilled' | 'rejected'

/** Заявка центра на курс. reason — причина отказа или передачи бесплатно. */
export interface CenterRequest {
  id: number
  courseId: number
  status: CenterRequestStatus
  note: string
  createdAt: string
  invoiceId: string | null
  /** Счёт по заявке: номер и сумма, сомони. */
  invoice?: { id: string; amount: number } | null
  reason: string
  course: Course | null
}

export interface OwnCoursePayload {
  title: string
  direction: string
  description: string
}

/** GET /centers/{id}/courses/catalog */
export interface CourseCatalog {
  items: CatalogCourse[]
  directions: string[]
}
