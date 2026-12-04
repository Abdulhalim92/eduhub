/** Выданные данные для входа: пароль временный, показывается один раз и нигде не хранится в открытом виде (BR-025). */
export interface IssuedCredentials {
  login: string
  password: string
  mustChange: boolean
  /** Кому выданы (владелец центра). */
  name: string
  /** Доступ уже был — это сброс пароля, логин прежний. */
  hadAccess: boolean
}

/** Кому выдать или сбросить доступ в кабинете центра: сотрудник или ученик (POST /centers/{id}/access). */
export interface UserAccessTarget {
  centerId: number
  kind: 'staff' | 'student'
  id: number
  name: string
  /** Доступ уже есть — сброс пароля, логин прежний; иначе первая выдача с логином. */
  hasAccess: boolean
}
