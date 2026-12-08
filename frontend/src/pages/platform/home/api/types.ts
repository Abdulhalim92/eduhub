/** GET /dashboard — показатели и очереди «Требует внимания» (backend/internal/modules/overview). */
export interface DashboardResponse {
  kpi: { centers: number; activeSubs: number; overdraft: number; smsRemaining: number }
  attention: { moderationPending: number; expiring: number; churn: number; nearLimit: number; blocked: number; total: number }
}

/** Счётчики очередей «Требует внимания» и быстрых фильтров реестра. */
export interface Attention {
  /** Филиалы, ожидающие модерации каталога. */
  moderation: number
  /** Подписка истекает в ближайшие 14 дней (BR: isExpiring). */
  expiring: number
  /** Не заходили больше 10 дней (Churn Risk). */
  churn: number
  /** Использование лимита тарифа ≥ 80 % (BR-021). */
  nearLimit: number
  /** Баланс на платформе ушёл в минус. */
  overdraft: number
  /** Заблокированные центры. */
  blocked: number
  /** Сумма очередей «Требует внимания» — считает сервер. */
  total: number
}

/** Показатели «Главной» из данных сервера: реестр центров, каталог тарифов, SMS-пакеты. */
export interface HomeKpi {
  centers: number
  newMonth: number
  activeSubs: number
  /** Доля центров с активной подпиской, %. */
  activeSharePct: number
  /** Выручка по тарифам в месяц, сомони. */
  mrr: number
  paidCenters: number
  /** Остаток SMS во всех проданных пакетах. */
  smsLeft: number
  /** Пакетов с остатком ≤ 10 %. */
  smsLowPackages: number
}
