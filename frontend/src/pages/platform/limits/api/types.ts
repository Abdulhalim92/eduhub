import type { CenterDto } from '@/features/centers/api/types'

export type LimitMetric = 'any' | 'staff' | 'storage' | 'branches'

export type NearLimitStatus = 'all' | 'nooffer' | 'offered' | 'pending' | 'full'

export type NearLimitSort = 'usage' | 'potential' | 'name'

/** GET /plans/near-limit?threshold= — центры, у которых хотя бы один лимит загружен на порог и больше (BR-021).
   Загрузка (usage, worst), предложение (offer), рекомендуемый тариф (suggestion) и открытый счёт (pendingChange) — в самом CenterDto. */
export interface NearLimitList {
  items: CenterDto[]
  meta: { count: number; withOffer: number; threshold: number }
}

/** Строка списка: центр и загрузка по выбранной метрике (any — самый загруженный лимит), %. */
export interface NearLimitEntry {
  center: CenterDto
  metricPct: number
}
