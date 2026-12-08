/* Имена учеников, сотрудников и групп по id для финансовых списков и инвентаря. Если сервер уже отдал имя в DTO
   (known), берётся оно; иначе — из справочников центра (до 100 записей). */
import { useTranslation } from 'react-i18next'
import { useCabinet } from './cabinet-context'
import { useGetGroupDirectoryQuery, useGetStaffDirectoryQuery, useGetStudentNamesQuery } from './api/directoryApi'

export function useNames() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const id = center?.id ?? 0
  const students = useGetStudentNamesQuery(id, { skip: !center }).data ?? {}
  const groups = useGetGroupDirectoryQuery(id, { skip: !center }).data ?? []
  const groupName = Object.fromEntries(groups.map(g => [g.id, g.name]))
  const staff = Object.fromEntries((useGetStaffDirectoryQuery(id, { skip: !center }).data ?? []).map(s => [s.id, s.name]))
  return {
    student: (sid: number, known?: string) => known || (students[sid] ?? t('finance2.studentNo', { id: sid })),
    staff: (sid: number) => staff[sid] ?? t('finance2.staffNo', { id: sid }),
    group: (gid: number | null | undefined, known?: string) => known || (gid ? (groupName[gid] ?? t('finance2.groupNo', { id: gid })) : '—'),
  }
}
