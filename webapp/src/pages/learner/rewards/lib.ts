/* Каталог наград: фильтры и подписи. Каталог и заказы сервер отдаёт целиком (у центра десятки наград), поэтому фильтр
   и страницы по 10 — на клиенте; порядок каталога — с сервера (по цене). */
import type { BadgeTone } from '@/global/components/StatusBadge'
import type { RewardItem, RewardOrder } from './types'

export const ORDER_FILTERS = ['all', 'pending', 'issued', 'cancelled'] as const
export type OrderFilter = (typeof ORDER_FILTERS)[number]

export const ORDER_TONE: Record<string, BadgeTone> = { pending: 'amber', issued: 'emerald', cancelled: 'slate' }

/** Категории каталога в порядке первого появления. */
export const categoriesOf = (items: RewardItem[]) => [...new Set(items.map(i => i.category).filter(Boolean))]

/** Каталог по категории (пусто — все) и «Хватает баллов». */
export const filterCatalog = (items: RewardItem[], category: string, affordableOnly: boolean) =>
  items.filter(i => (!category || i.category === category) && (!affordableOnly || i.affordable))

export const filterOrders = (orders: RewardOrder[], f: OrderFilter) => (f === 'all' ? orders : orders.filter(o => o.status === f))

/** Сколько баллов не хватает на награду. */
export const shortOf = (item: RewardItem, balance: number) => Math.max(0, item.price - balance)
