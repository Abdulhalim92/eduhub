/* «Сотрудники» кабинета центра (CTR-STF-010). Ответы сервера — backend/internal/modules/cabinet (staff.go, dto.go). */
import type { IssuedCredentials } from '@/features/access/api/types'

export interface StaffMember {
  id: number
  name: string
  role: string
  roleLabel: string
  phone: string
  hiredAt: string
  hasAccess: boolean
  /** suspended — приостановлен при переходе на «Старт» (BR-044): входить не может, данные сохранены. Поле пока не отдаётся сервером. */
  status?: 'active' | 'suspended'
}

/** Использование лимита сотрудников по тарифу (BR-023): canAdd и nearLimit (BR-021) решает сервер. */
export interface StaffMeta {
  used: number
  limit: number
  canAdd: boolean
  nearLimit: boolean
  planName: string
}

export interface StaffQuery {
  centerId: number
  role: string
  q: string
  page: number
  pageSize: number
}

/** GET /centers/{id}/staff. counts — по ролям среди всех активных сотрудников (без учёта фильтра). */
export interface StaffResponse {
  items: StaffMember[]
  total: number
  roles: Record<string, string>
  counts: Record<string, number>
  meta: StaffMeta
}

export interface AddStaffPayload {
  name: string
  role: string
  phone: string
  login: string
}

/** POST /centers/{id}/staff: сотрудник и данные для входа (пароль — один раз, BR-025). */
export interface AddStaffResult {
  staff: StaffMember
  credentials: IssuedCredentials
}
