/* «Филиалы и каталог» (PLT-MOD-040, PLT-MOD-050): заявки центра на публикацию филиала. Ответы сервера — backend/internal/modules/moderation/dto.go. */

export type BranchStatus = 'pending' | 'published' | 'returned' | 'rejected'

export interface Point {
  lat: number
  lng: number
}

export interface BranchDesc {
  ru: string
  tj: string
  en: string
}

/** Заявка филиала. reason — комментарий модерации (возврат или отказ). */
export interface BranchRequest {
  id: number
  branch: string
  city: string
  district: string
  address: string
  phone: string
  gps: Point
  desc: BranchDesc
  status: BranchStatus
  reason: string
  /** Когда отправлена. */
  submittedAt?: string
}

/** GET /centers/{id}/branches: заявки, лимит филиалов тарифа (BR-018), города для формы. */
export interface BranchesResponse {
  items: BranchRequest[]
  meta: { limit: number; used: number; plan: string }
  cities: string[]
}

export interface BranchInput {
  branch: string
  city: string
  district: string
  address: string
  phone: string
  gps: { lat: number | null; lng: number | null }
  desc: BranchDesc
}
