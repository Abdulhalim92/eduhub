/* Фильтры расписания в адресе: филиал, преподаватель. */
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetScheduleQuery } from './api/scheduleApi'

export function useScheduleFilters() {
  return useUrlFilters({ branch: '', teacherId: '' })
}

export type ScheduleFilters = ReturnType<typeof useScheduleFilters>

export function useSchedule(f: ScheduleFilters) {
  const { center } = useCabinet()
  return useGetScheduleQuery({ centerId: center?.id ?? 0, ...f.values }, { skip: !center })
}
