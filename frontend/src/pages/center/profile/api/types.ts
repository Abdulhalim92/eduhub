/* «Профиль центра» (CTR-PRF-010). Ответ сервера — backend/internal/modules/cabinet/profile.go. */
import type { CenterDto, UsageItem } from '@/features/centers/api/types'

export interface CenterProfileInfo {
  /** Пусто — у нового центра направление не указано. */
  direction: string
  description: string
  foundedYear: number | null
  students: number
  logo: string
  banner: string
  staffRoles: { key: string; label: string; count: number }[]
}

/** Лимит тарифа с метками: near — порог «у лимита» (BR-021), full — лимит исчерпан. */
export interface ProfileUsage extends UsageItem {
  near: boolean
  full: boolean
}

/** Операция по балансу на платформе в профиле: пополнение (topup) или списание (charge). */
export interface ProfileLedgerItem {
  at: string
  type: 'topup' | 'charge' | 'storno'
  /** > 0 — пополнение, < 0 — списание. */
  amount: number
  balanceAfter: number
  comment: string
}

/** GET /centers/{id}/profile: метки лимитов — в center.usage, последние операции — ledger. */
export interface ProfileResponse {
  center: CenterDto
  profile: CenterProfileInfo
  ledger?: ProfileLedgerItem[] | null
}

export interface Profile {
  center: CenterDto
  profile: CenterProfileInfo
  usage: ProfileUsage[]
  /** null — сервер не прислал операции по балансу. */
  ledger: ProfileLedgerItem[] | null
}
