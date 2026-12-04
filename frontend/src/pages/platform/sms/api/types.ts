/* «Биллинг SMS» (PLT-SMS-010…030): каталог пакетов и история продаж. Ответы сервера — backend/internal/modules/sms/dto.go. */
import type { SmsPackage, SmsSale } from '@/features/sms/api/types'

/** GET /sms/packages — каталог и сводка: остаток SMS во всех продажах, выручка, продаж с остатком ≤ 10 %. */
export interface SmsCatalog {
  packages: SmsPackage[]
  summary: { total: number; revenue: number; low: number }
}

/** Фильтр «статус»: оплачено, бонус или «заканчиваются» (остаток ≤ 10 % пакета). */
export type SaleStatus = 'all' | 'paid' | 'bonus' | 'low'

export interface SalesQuery {
  q: string
  status: SaleStatus
  packageId: string
  page: number
  pageSize: number
}

/** GET /sms/sales — страница продаж; счётчики считаются по всем продажам. */
export interface SalesResponse {
  items: SmsSale[]
  total: number
  page: number
  pageSize: number
  counts: { paid: number; bonus: number; low: number }
}

/** PUT /sms/packages/{id} — новая цена действует на новые продажи (BR-020); причина обязательна. */
export interface UpdatePackagePayload {
  price: number | null
  description: string
  reason: string
}
