/* «Ученики» кабинета центра (CTR-USR-010). Ответы сервера — backend/internal/modules/cabinet (dto.go, students.go). */
import type { IssuedCredentials } from '@/features/access/api/types'

export type UserStatus = 'active' | 'blocked'

/** Ученик центра. Филиал — по его группе (пусто, если группы нет). */
export interface CenterUser {
  /** Уникален в списке: «s8». */
  key: string
  id: number
  name: string
  phone: string
  branch: string
  status: UserStatus
  statusLabel: string
  hasAccess: boolean
}

export interface UsersQuery {
  centerId: number
  branch: string
  q: string
  page: number
  pageSize: number
}

/** GET /centers/{id}/users: страница списка учеников и справочники для фильтров и добавления. */
export interface UsersResponse {
  items: CenterUser[]
  total: number
  branches: string[]
  /** Действующие группы — для добавления ученика. */
  groups: { id: number; name: string }[]
}

export interface AddStudentPayload {
  name: string
  phone: string
  login: string
  groupId: number | null
}

/** POST /centers/{id}/students: ученик и выданные данные для входа (пароль — один раз, BR-025). */
export interface AddStudentResult {
  student: { id: number; name: string }
  credentials: IssuedCredentials
}
