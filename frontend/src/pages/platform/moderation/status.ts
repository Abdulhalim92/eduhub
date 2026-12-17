import type { ModerationStatus } from './api/types'
import type { BadgeTone } from '@/global/components/StatusBadge'

export const MOD_STATUS_TONE: Record<ModerationStatus, BadgeTone> = {
  pending: 'amber',
  published: 'emerald',
  returned: 'amber',
  rejected: 'rose',
}
