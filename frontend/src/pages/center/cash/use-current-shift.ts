/* Текущая открытая смена кассы — GET /centers/{id}/cash/shifts/current (null, если смена не открыта). */
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetCurrentShiftQuery } from './api/cashApi'

export function useCurrentShift() {
  const { center } = useCabinet()
  return useGetCurrentShiftQuery(center?.id ?? 0, { skip: !center }).data ?? null
}
