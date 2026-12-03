/* «Тарифы и лимиты» (PLT-TRF-010): типы ответа сервера (backend/internal/modules/plans/dto.go) и данных экрана. */

export type PlanModuleKey = 'payroll' | 'inventory' | 'crm' | 'geo'
export type PlanModules = Record<PlanModuleKey, boolean>

export interface PlanLimits {
  staff: number
  storageGb: number
  branches: number
}

/** Тариф, как его отдаёт сервер. Цена и выручка — целые сомони. */
export interface PlanResponse {
  id: string
  name: string
  price: number
  limits: PlanLimits
  modules: PlanModules
  active: boolean
  /** Бесплатный тариф («Старт») назначается новым центрам: цена всегда 0, в архив не переносится. */
  isFree: boolean
  /** Активных центров на тарифе. */
  centers: number
  /** Выручка в месяц: центры × цена. */
  mrr: number
}

/** GET /plans */
export interface PlansListResponse {
  items: PlanResponse[]
  meta: { total: number; active: number; paidCenters: number; mrr: number; nearLimit: number }
}

/** Метка на карточке: premium — самый дорогой активный тариф, popular — платный с наибольшим числом центров. */
export type PlanBadge = 'premium' | 'popular' | null

export interface Plan extends PlanResponse {
  badge: PlanBadge
}

/** Каталог для экрана: все тарифы (по цене), активные — для матрицы функций, сводка над карточками. */
export interface PlansCatalog {
  plans: Plan[]
  active: Plan[]
  summary: PlansListResponse['meta']
}

/** Лимиты из формы: пустое поле — null, сервер ответит ошибкой под полем. */
export type PlanLimitsInput = { [K in keyof PlanLimits]: number | null }

/** POST /plans — VALIDATION с fields: name, price, staff, storageGb, branches. */
export interface CreatePlanPayload {
  name: string
  price: number | null
  limits: PlanLimitsInput
  modules: PlanModules
}

/** PATCH /plans/{id} — все поля необязательны. Лимит ниже использования центра — VALIDATION с именем центра; архив тарифа с центрами — CONFLICT. */
export interface UpdatePlanPayload {
  price?: number | null
  limits?: PlanLimitsInput
  modules?: PlanModules
  active?: boolean
}
