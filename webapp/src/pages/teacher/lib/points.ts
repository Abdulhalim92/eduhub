/* Пакетное начисление баллов группе (LRN-TCH-040), по образцу group_points_batch_sheet.dart: одинаковое количество каждому
   выбранному ученику, общая сумма не больше остатка бюджета. Сервер принимает начисление по одному ученику, поэтому
   запросы идут последовательно: после каждого ответа известен остаток, при первой ошибке остальные не отправляются. */
import type { GrantPointsResult } from '../api/types'

export const POINTS_MAX = 10_000
export const REASON_MIN = 5

export type BatchProblem = 'noStudents' | 'badAmount' | 'overLimit' | 'badReason' | 'exhausted'

/** Первая причина, по которой начислить нельзя, или null. amount — NaN, если поле не число. */
export function batchProblem(students: number, amount: number, remaining: number, reason: string): BatchProblem | null {
  if (remaining <= 0) return 'exhausted'
  if (students < 1) return 'noStudents'
  if (!Number.isInteger(amount) || amount < 1 || amount > POINTS_MAX) return 'badAmount'
  if (students * amount > remaining) return 'overLimit'
  if ([...reason.trim()].length < REASON_MIN) return 'badReason'
  return null
}

export type BatchOutcome = { granted: number; total: number; remaining: number | null; error: unknown | null }

/** Последовательно начисляет каждому ученику. onGranted — после каждого успеха (убрать ученика из выбора, обновить остаток). */
export async function runBatch(
  studentIds: number[],
  grant: (studentId: number) => Promise<GrantPointsResult>,
  onGranted: (res: GrantPointsResult) => void,
): Promise<BatchOutcome> {
  let granted = 0
  let remaining: number | null = null
  for (const id of studentIds) {
    try {
      const res = await grant(id)
      granted++
      remaining = res.remaining
      onGranted(res)
    } catch (error) {
      return { granted, total: studentIds.length, remaining, error }
    }
  }
  return { granted, total: studentIds.length, remaining, error: null }
}
