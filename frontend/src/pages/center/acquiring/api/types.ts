/* «Эквайринг» (CTR-FIN-060, INT-ACQ-010): подключения платёжного шлюза и поступления, которые не удалось сопоставить с учеником.
   Ответы сервера — backend/internal/modules/acquiring/dto.go. */

/** Подключение: token — часть адреса webhook; secret приходит только при создании (показывается один раз). */
export interface Connection {
  id: number
  token: string
  secret?: string
  provider: string
  active: boolean
}

/** Поступление без сопоставленного ученика: studentRef — что прислал шлюз. */
export interface Unmatched {
  id: number
  eventId: string
  amount: number
  studentRef: string
  resolved: boolean
  createdAt: string
}
