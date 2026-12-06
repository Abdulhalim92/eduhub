export type CenterStatus = 'active' | 'blocked'

/** Состояние подписки (BR-034): grace — льготные 7 дней, read_only — только чтение, suspended — вход заблокирован. */
export type SubscriptionState = 'active' | 'grace' | 'read_only' | 'suspended'

/** Использование лимита тарифа: сотрудники, хранилище, филиалы. */
export interface UsageItem {
  key: 'staff' | 'storage' | 'branches'
  /** Подпись с сервера («Филиалы») — для отображения; в коде сравнивать по key. */
  label: string
  used: number
  limit: number
  pct: number
  /** Порог «у лимита» достигнут (BR-021) и лимит исчерпан — решает сервер. */
  near?: boolean
  full?: boolean
}

/** Открытый счёт на смену тарифа (тариф сменится после оплаты, BR-001; при отсрочке — уже сменён, ждёт оплаты, PLT-TRF-030). */
export interface PendingPlanChange {
  invoiceId: string
  planId: string
  planName: string
  amount: number
  deferred: boolean
  dueAt: string | null
  overdue: boolean
}

/** ok — баланс ≥ 0; overdraft и critical — баланс в минусе (critical сервер ставил при глубоком минусе; овердрафт отключён, Q-002). */
export type FinanceStatus = 'ok' | 'overdraft' | 'critical'

/** Центр в реестре и виджетах платформы. */
export interface CenterDto {
  id: number
  name: string
  city: string
  owner: string
  phone: string
  /** Название тарифа: «Старт», «Базовый», «Про», «Бизнес». */
  plan: string
  status: CenterStatus
  subscriptionState: SubscriptionState
  /** Дней с последнего входа (0 — сегодня). */
  loginDays: number
  /** Ещё ни разу не входили (новый центр). */
  neverLogged?: boolean
  /** Уроков за последние 7 дней. */
  lessons7d: number
  /** Дней до конца подписки: < 0 — просрочена, null — не истекает (бесплатный тариф). */
  expiresIn: number | null
  /** Баланс на платформе, сомони. Ниже нуля — долг центра перед платформой (остался с периода до отключения овердрафта, Q-002). */
  balance: number
  /** Доступно к расходу; считает сервер (BR-005: овердрафт отключён — не больше баланса). */
  available: number
  financeStatus: FinanceStatus
  /** Цена тарифа в месяц; 0 — бесплатный. */
  monthlyPrice: number
  /** Остаток SMS во всех пакетах центра, шт. */
  smsBalance: number
  /** [занято, лимит] сотрудников. */
  staff: [number, number]
  staffPct: number
  usage: UsageItem[]
  pendingChange: PendingPlanChange | null
  /** Владельцу отправлено напоминание о продлении подписки. */
  reminded: boolean
  /** Номер открытого счёта на продление (PLT-DSH-030); null — не выставлен. */
  invoice: string | null
  /** Ответственный менеджер платформы (риск оттока). */
  manager: string | null
  /** Менеджер отметил контакт с центром. */
  contacted: boolean
  /** Оценка риска оттока 0–100 и уровень — считает сервер; null, если центр не в зоне риска. */
  riskScore: number | null
  riskLevel: RiskLevel | null
  /** Самый загруженный лимит (по нему центр «у лимита», BR-021). */
  worst: UsageItem
  /** Владельцу отправлено предложение перейти на тариф (PLT-TRF-040); снимается при смене тарифа. */
  offer: { planId: string; planName: string } | null
  /** Только в GET /plans/near-limit: следующий тариф дороже текущего и разница в цене, сомони/мес; null — тариф уже самый дорогой. */
  suggestion?: { planId: string; name: string; price: number; delta: number } | null
  isChurn: boolean
  isExpiring: boolean
  nearLimit: boolean
}

export type RiskLevel = 'high' | 'medium' | 'low'
