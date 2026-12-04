/* «Отзывы (NPS)»: оценки учеников и родителей 1–5 звёзд, ежемесячные и после пробного урока.
   Оценка ≤ 3 — тревожный сигнал директору (CTR-ANL-010). Ответ сервера — backend/internal/modules/nps/dto.go. */

export interface NpsResponse {
  id: number
  studentId: number
  student?: string
  /** monthly — ежемесячный опрос, trial — после пробного урока. */
  kind: 'monthly' | 'trial'
  /** YYYY-MM для monthly. */
  period: string | null
  stars: number
  comment: string
  alert: boolean
  createdAt: string
}

export interface NpsSummary {
  count: number
  avgStars: number
  /** Индекс 0 — одна звезда … индекс 4 — пять звёзд. */
  distribution: number[]
  alertCount: number
}

export interface NpsList {
  items: NpsResponse[]
  summary: NpsSummary
  total: number
}

export interface NpsQuery {
  centerId: number
  kind: string
  period: string
  alertOnly: string
  page: number
  pageSize: number
}
