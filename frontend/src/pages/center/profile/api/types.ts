/* «Профиль центра» (CTR-PRF-010). Ответ сервера — backend/internal/modules/cabinet/profile.go. */
import type { CenterDto, UsageItem } from '@/features/centers/api/types'
import type { LedgerEntry } from '@/features/finance/api/types'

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

/** GET /centers/{id}/profile. usage с метками и ledger сервер пока не присылает. */
export interface ProfileResponse {
  center: CenterDto
  profile: CenterProfileInfo
  usage?: ProfileUsage[]
  ledger?: LedgerEntry[]
}

export interface Profile {
  center: CenterDto
  profile: CenterProfileInfo
  usage: ProfileUsage[]
  /** null — сервер не присылает операции по балансу. */
  ledger: LedgerEntry[] | null
}
