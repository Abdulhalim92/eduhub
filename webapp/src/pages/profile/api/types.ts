/* Профиль (SYS-ACC-050, BR-050) и входящие приглашения (SYS-ACC-040): ответы backend/internal/modules/profile и invites. */

/** Свой профиль. studentPhotoUrl — фото ученика от родителя (только у ученика). */
export interface MyProfile {
  accountId: number
  phone: string
  displayName: string
  language: string
  avatarUrl: string | null
  studentPhotoUrl?: string | null
}

/** Профиль ребёнка для родителя: name — ФИО в центре (ведёт центр), displayName и фото — семья. */
export interface ChildProfile {
  studentId: number
  name: string
  displayName: string
  photoUrl: string | null
}

/** Ссылка на загрузку файла в хранилище (живёт 15 минут). */
export interface Upload {
  fileId: number
  uploadUrl: string
}

/** Приглашение в штат центра, ожидающее ответа. */
export interface Invite {
  id: number
  centerId: number
  centerName: string
  role: string
  roleLabel: string
  branchId: number | null
  branchName: string
  invitedBy: string
  invitedAt: string
  expiresAt: string
  status: string
}
