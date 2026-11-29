/* «Аналитика баллов» (CTR-COI-010): рейтинг учеников по баллам. Ответ сервера — backend/internal/modules/cabinet/analytics.go. */

export interface RatedStudent {
  id: number
  name: string
  group: string
  branch: string
  coin: number
  status: 'active' | 'blocked'
  /** Место в рейтинге с учётом страницы — считается при разборе ответа (сервер сортирует по убыванию баллов). */
  rank: number
}

export interface AnalyticsQuery {
  centerId: number
  groupId: string
  q: string
  coinFrom: string
  coinTo: string
  page: number
  pageSize: number
}

export interface AnalyticsResponse {
  items: RatedStudent[]
  total: number
  /** Итоги по выборке: учеников, всего баллов, в среднем на ученика. */
  totals: { students: number; coin: number; avg: number }
  groups: { id: number; name: string }[]
}
