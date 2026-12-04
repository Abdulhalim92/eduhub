/* Страница курса (PLT-MKT-020…110): программа «модуль → урок → материал», покупатели, заявки центров.
   Ответы сервера — backend/internal/modules/marketplace (dto.go, requests.go). */
export type { CourseModule, CourseResponse, CourseView, Lesson, Material, MaterialType } from '@/features/course/api/types'

/** Как центр получил курс: счёт, списание с баланса, бесплатно. */
export type AccessSource = 'invoice' | 'balance' | 'bonus'

/** Покупатель курса (PLT-MKT-110). version — число уроков и тестов на дату получения (BR-015). */
export interface Buyer {
  id: number
  centerId: number
  centerName: string
  city: string
  source: AccessSource
  invoiceId: string | null
  reason: string
  grantedAt: string
  status: 'active' | 'revoked'
  revokedAt: string | null
  revokeReason: string
  version?: { lessons: number; tests: number }
}

export type RequestStatus = 'new' | 'invoiced' | 'fulfilled' | 'rejected'

/** Заявка центра на курс (PLT-MKT-070). */
export interface CourseRequest {
  id: number
  centerId: number
  centerName: string
  city: string
  courseId: number
  status: RequestStatus
  note: string
  createdAt: string
  invoiceId: string | null
  /** Причина отказа или передачи бесплатно. */
  reason: string
  decidedAt: string | null
}

/** Обработка заявки: счёт, списание с баланса, бесплатно (причина), отказ (причина). */
export type RequestAction = 'invoice' | 'balance' | 'bonus' | 'reject'

export interface RequestsResponse {
  items: CourseRequest[]
  counts: Record<RequestStatus, number>
}
