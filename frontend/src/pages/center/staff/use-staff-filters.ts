/* Фильтры списка сотрудников в адресе: роль, поиск, страница. Страницы — на сервере. */
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { PAGE_SIZE } from '@/lib/pager'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetStaffQuery } from './api/staffApi'

export function useStaffFilters() {
  return useUrlFilters({ role: '', q: '' })
}

export type StaffFilters = ReturnType<typeof useStaffFilters>

export function useStaff(f: StaffFilters) {
  const { center } = useCabinet()
  return useGetStaffQuery({ centerId: center?.id ?? 0, ...f.values, page: f.page, pageSize: PAGE_SIZE }, { skip: !center })
}
