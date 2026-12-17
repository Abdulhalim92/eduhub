/* Фильтры списка групп в адресе: курс, филиал, преподаватель, статус, страница. Страницы — на сервере. */
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { PAGE_SIZE } from '@/lib/pager'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetGroupsQuery } from './api/groupsApi'

export const STATUSES = ['', 'active', 'archived'] as const

export function useGroupsFilters() {
  return useUrlFilters({ course: '', branch: '', teacherId: '', status: '' }, { status: STATUSES })
}

export type GroupsFilters = ReturnType<typeof useGroupsFilters>

export function useGroups(f: GroupsFilters) {
  const { center } = useCabinet()
  return useGetGroupsQuery({ centerId: center?.id ?? 0, ...f.values, page: f.page, pageSize: PAGE_SIZE }, { skip: !center })
}
