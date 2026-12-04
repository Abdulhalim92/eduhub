/* «Пользователи» кабинета центра (CTR-USR-010). Ответы сервера — backend/internal/modules/cabinet (dto.go, students.go). */
import type { IssuedCredentials } from '@/features/access/api/types'

export type UserStatus = 'active' | 'blocked'

/** Сотрудник или ученик в общем списке. Филиал ученика — по его группе; у сотрудника пусто. */
export interface CenterUser {
  /** Уникален в списке: «t10» — сотрудник, «s8» — ученик. */
  key: string
  kind: 'staff' | 'student'
  id: number
  name: string
  phone: string
  role: string
  roleLabel: string
  branch: string
  status: UserStatus
  statusLabel: string
  hasAccess: boolean
}

export interface UsersQuery {
  centerId: number
  role: string
  branch: string
  q: string
  page: number
  pageSize: number
}

/** GET /centers/{id}/users: страница списка и справочники для фильтров и добавления. */
export interface UsersResponse {
  items: CenterUser[]
  total: number
  /** Роль → подпись: { student: 'Студент', teacher: 'Преподаватель', … }. */
  roles: Record<string, string>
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
  credentials: Omit<IssuedCredentials, 'name' | 'hadAccess'>
}
