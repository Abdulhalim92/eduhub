/* Фильтры списка учеников в адресе: филиал, поиск, страница. Страницы — на сервере. */
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { PAGE_SIZE } from '@/lib/pager'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetUsersQuery } from './api/usersApi'

export function useUsersFilters() {
  return useUrlFilters({ branch: '', q: '' })
}

export type UsersFilters = ReturnType<typeof useUsersFilters>

export function useUsers(f: UsersFilters) {
  const { center } = useCabinet()
  return useGetUsersQuery({ centerId: center?.id ?? 0, ...f.values, page: f.page, pageSize: PAGE_SIZE }, { skip: !center })
}
