import type { CenterDto } from '@/features/centers/api/types'

export type LimitMetric = 'any' | 'staff' | 'storage' | 'branches'

export type NearLimitStatus = 'all' | 'nooffer' | 'offered' | 'pending' | 'full'

export type NearLimitSort = 'usage' | 'name'

/** GET /plans/near-limit — центры, у которых хотя бы один лимит загружен на 80 % и больше (порог — на сервере, BR-021).
   Загрузка (usage, worst), предложение (offer) и открытый счёт на смену тарифа (pendingChange) — в самом CenterDto. */
export interface NearLimitList {
  items: CenterDto[]
  meta: { count: number; withOffer: number }
}

/** Строка списка: центр и загрузка по выбранной метрике (any — самый загруженный лимит), %. */
export interface NearLimitEntry {
  center: CenterDto
  metricPct: number
}
