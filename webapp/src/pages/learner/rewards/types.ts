/* Награды за баллы (CTR-CIN-020, BR-055): ответы /me/rewards, /me/reward-orders и /me/children/{sid}/… (backend/internal/modules/rewards). */

/** Награда каталога центра. remaining — null: без ограничения; affordable — баллов ученика хватает (считает сервер). */
export interface RewardItem {
  id: number
  name: string
  category: string
  description: string
  /** Предподписанная ссылка на картинку (15 минут); null — картинки нет. */
  imageUrl: string | null
  price: number
  remaining: number | null
  affordable: boolean
}

/** Каталог: активные награды с остатком и баланс баллов ученика. */
export interface RewardCatalog {
  balance: number
  items: RewardItem[]
}

/** Заказ: pending — ждёт выдачи, issued — выдан, cancelled — отменён центром с причиной (баллы вернулись). */
export type OrderStatus = 'pending' | 'issued' | 'cancelled'
export interface RewardOrder {
  id: number
  rewardId: number
  rewardName: string
  points: number
  status: OrderStatus | string
  cancelReason: string
  issuedAt: string | null
  cancelledAt: string | null
  createdAt: string
}
