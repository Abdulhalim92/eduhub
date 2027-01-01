/* Достижения группы (BR-052): порядок видов, подпись значения и список месяцев. Рассчитывает воркер за прошлый месяц. */
import { rankOf as rank } from '@/lib/achievements'
import type { GroupAchievement } from '../api/types'

export { KIND_ORDER, valueLabel, type ValueLabel } from '@/lib/achievements'

/** Новые месяцы выше; внутри месяца — по виду, затем по имени и id ученика. */
export const sortAchievements = (items: GroupAchievement[]) =>
  [...items].sort((a, b) => b.period.localeCompare(a.period) || rank(a.kind) - rank(b.kind) || a.studentName.localeCompare(b.studentName) || a.studentId - b.studentId)

/** Месяцы, за которые есть достижения, новые первыми. */
export const periodsOf = (items: GroupAchievement[]) => [...new Set(items.map(a => a.period))].sort((a, b) => b.localeCompare(a))
