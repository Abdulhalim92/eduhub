/* Фильтры журнала в адресе: поиск, действие, тип объекта, период, страница. */
import { PAGE_SIZE } from '@/lib/pager'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetAuditQuery } from './api/auditApi'

export const ENTITY_TYPES = ['', 'center', 'plan', 'course', 'sms-package'] as const
export const PERIODS = ['0', '1', '7', '30'] as const

export function useAuditFilters() {
  return useUrlFilters({ q: '', action: '', entityType: '', days: '0' }, { entityType: ENTITY_TYPES, days: PERIODS })
}

export type AuditFilters = ReturnType<typeof useAuditFilters>

export function useAudit(f: AuditFilters) {
  return useGetAuditQuery({ ...f.values, page: f.page, pageSize: PAGE_SIZE })
}
