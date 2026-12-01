/* «Журнал аудита» (PLT-AUD-010, PLT-AUD-020). Ответ сервера — backend/internal/modules/auditlog/dto.go. */

/** Запись журнала: неизменяема (BR-010). before / after — произвольные объекты «Было → Стало». */
export interface AuditEntry {
  id: number
  at: string
  actor: { name: string; role: string }
  ip: string | null
  device: string | null
  /** Код действия: «balance.topup», «plan.changed» … */
  action: string
  entity: { type: string; id: string | null; name: string }
  before: Record<string, unknown> | null
  after: Record<string, unknown> | null
  reason: string
}

export interface AuditQuery {
  q: string
  action: string
  entityType: string
  /** 0 — за всё время; 1, 7, 30 — последние дни. */
  days: string
  page: number
  pageSize: number
}

export interface AuditResponse {
  items: AuditEntry[]
  /** Записей по фильтрам и всего в журнале. */
  total: number
  allTotal: number
  /** Действия, которые есть в журнале, — для фильтра. */
  actions: string[]
}
