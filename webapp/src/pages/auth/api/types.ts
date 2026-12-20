/** Пользователь после входа: активный центр и роль (BR-035 — роль привязана к паре «человек + центр»). */
export interface Session {
  login: string
  name: string
  role: string
  roleLabel: string
  centerId: number
  centerName: string
  /** Ученик: id карточки ученика в центре. */
  studentId?: number
}

/* ---------- вход по телефону и SMS-коду (SYS-ACC-030, BR-035; backend/internal/modules/identity) ---------- */

/** POST /auth/otp/request. В разработке SMS-шлюза нет: сервер пишет код в свой лог. */
export interface OtpRequested {
  status: 'sent'
}

/** Членство «человек + центр + роль». */
export interface Membership {
  tenantId: number
  tenantName: string
  role: string
  branchId?: number
}

/** Сессия входа по коду и после выбора членства (MobileSession сервера). */
export interface OtpSessionResponse {
  accountId: number
  phone: string
  name: string
  tenantId: number
  tenantName: string
  role: string
  roleLabel?: string
  studentId?: number
  token: string
  refreshToken: string
}

/** POST /auth/otp/verify: одно членство — сразу сессия; несколько или ни одного — токен выбора и список. */
export interface OtpVerifyResponse {
  session?: OtpSessionResponse
  selectToken?: string
  memberships?: Membership[]
}

export type OtpResult = { kind: 'signedIn'; signedIn: SignedIn } | { kind: 'choose'; selectToken: string; memberships: Membership[] }

/** Ответ POST /auth/login и /auth/password (backend/internal/auth Session). У SuperAdmin центра нет — null. */
export interface PasswordSessionResponse {
  login: string
  role: string
  roleLabel: string
  name: string
  centerId: number | null
  centerName: string | null
  /** Пароль временный — до входа его нужно сменить. */
  mustChange: boolean
  token?: string
  refreshToken?: string
}

/** Вход для экрана: пользователь отдельно, токены — только для хранилища сессии. */
export interface SignedIn {
  session: Session
  token: string | null
  refreshToken: string | null
}

/** GET /me: кто вошёл и все его членства — для переключения центра и роли в профиле. */
export interface Me {
  accountId: number
  phone: string
  name: string
  locale: string
  current?: Membership
  studentId?: number
  memberships: Membership[]
}
