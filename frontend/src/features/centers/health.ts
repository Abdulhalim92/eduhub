/* «Здоровье» центра одной строкой для реестра и страницы центра: главный признак и пояснение.
   Признаки считает сервер (status, balance, expiresIn, isExpiring, isChurn, riskScore); здесь только порядок, в котором их показывать:
   заблокирован → баланс в минусе → подписка просрочена → истекает → риск оттока → активен. */
import type { TFunction } from 'i18next'
import type { BadgeTone } from '@/global/components/StatusBadge'
import type { CenterDto } from './api/types'
import { expiryLabel } from './expiry-label'

export type CenterHealth = { tone: Extract<BadgeTone, 'emerald' | 'amber' | 'rose'>; label: string; sub: string | null }

export function centerHealth(t: TFunction, c: CenterDto): CenterHealth {
  const risk = c.riskScore !== null ? t('center.health.risk', { score: c.riskScore }) : null
  if (c.status === 'blocked') return { tone: 'rose', label: t('center.status.blocked'), sub: risk }
  if (c.balance < 0) return { tone: 'rose', label: t('center.finance.overdraft'), sub: risk }
  if (c.expiresIn !== null && c.expiresIn < 0) return { tone: 'rose', label: t('center.health.overdue', { count: -c.expiresIn }), sub: risk }
  if (c.isExpiring && c.expiresIn !== null) return { tone: 'amber', label: t('center.health.expiring'), sub: t('center.health.expiringSub', { value: expiryLabel(t, c.expiresIn) }) }
  if (c.isChurn) return { tone: 'amber', label: t('center.status.churn'), sub: risk }
  return { tone: 'emerald', label: t('center.status.active'), sub: risk ?? t('center.health.ok') }
}

/** Цвет точки «здоровья». */
export const healthDot: Record<CenterHealth['tone'], string> = { emerald: 'bg-emerald-500', amber: 'bg-amber-500', rose: 'bg-rose-500' }
