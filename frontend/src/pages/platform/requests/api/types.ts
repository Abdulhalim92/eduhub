/* Заявки центров на подключение (PLT-CTR-070). Ответ сервера — backend/internal/modules/signup/review.go. */
import type { CenterDto } from '@/features/centers/api/types'

export type RequestStatus = 'pending' | 'processed' | 'declined'

export interface ConnectRequest {
  id: number
  /** «REQ-12» — номер, который увидел центр после отправки. */
  number: string
  centerName: string
  city: string
  direction: string
  ownerName: string
  phone: string
  email: string
  comment: string
  status: RequestStatus
  /** Центр, созданный при одобрении. */
  centerId: number | null
  declineReason: string
  createdAt: string
}

export interface ConnectRequestsList {
  items: ConnectRequest[]
  total: number
  page: number
  pageSize: number
}

export interface ConnectRequestsQuery {
  status: RequestStatus | 'all'
  page: number
  pageSize: number
}

/** Одобрение: название (пусто — из заявки) и логин администратора центра. */
export interface ApproveInput {
  name: string
  adminLogin: string
}

/** Созданный центр и данные для входа администратора: пароль временный, показывается один раз (BR-025). */
export interface ApproveResult {
  center: CenterDto
  login: string
  password: string
}
