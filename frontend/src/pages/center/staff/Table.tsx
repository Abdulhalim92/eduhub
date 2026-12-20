/* Список сотрудников: ФИО, роль, телефон, дата приёма. Действия: выдать доступ или сбросить пароль, уволить (с причиной). */
import { KeyRound, UserMinus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import { Person } from '@/global/components/Person'
import type { RowAction } from '@/global/components/RowActions'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import type { UserAccessTarget } from '@/features/access/api/types'
import { UserAccessDialog } from '@/features/access/UserAccessDialog'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatDay, formatPhone } from '@/lib/format'
import type { StaffMember } from './api/types'
import { DismissDialog, type DismissTarget } from './components/DismissDialog'
import { useStaff, type StaffFilters } from './use-staff-filters'

export function Table({ filters: f }: { filters: StaffFilters }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const query = useStaff(f)
  const data = query.data
  const [access, setAccess] = useState<UserAccessTarget | null>(null)
  const [dismiss, setDismiss] = useState<DismissTarget | null>(null)
  const writable = center?.status === 'active'

  const columns: Column<StaffMember>[] = [
    { key: 'name', header: t('staff.columns.name'), card: 'title', cell: s => (
        <span className="flex items-center gap-2">
          <Person name={s.name} />
          {s.status === 'suspended' && <StatusBadge tone="amber">{t('staff.suspended')}</StatusBadge>}
        </span>
      ) },
    { key: 'role', header: t('staff.columns.role'), cell: s => <StatusBadge tone={s.role === 'teacher' ? 'indigo' : 'slate'}>{s.roleLabel}</StatusBadge> },
    { key: 'phone', header: t('staff.columns.phone'), className: 'tabular-nums text-slate-600', cell: s => formatPhone(s.phone) },
    { key: 'hired', header: t('staff.columns.hired'), className: 'text-slate-500', cell: s => formatDay(s.hiredAt) },
  ]

  const actions = (s: StaffMember): RowAction[] =>
    !center
      ? []
      : [
          {
            label: s.hasAccess ? t('users.menu.reset') : t('users.menu.issue'),
            hint: s.hasAccess ? t('users.menu.resetHint') : t('users.menu.issueHint'),
            icon: KeyRound,
            onSelect: () => setAccess({ centerId: center.id, kind: 'staff', id: s.id, name: s.name, hasAccess: s.hasAccess }),
          },
          { label: t('staff.menu.dismiss'), hint: t('staff.menu.dismissHint'), icon: UserMinus, onSelect: () => setDismiss({ centerId: center.id, id: s.id, name: s.name }) },
        ]

  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data?.items}
          columns={columns}
          rowKey={s => s.id}
          rowLabel={s => s.name}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: f.isFiltered() ? t('staff.emptyFiltered') : t('staff.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          actions={writable ? actions : undefined}
          refreshing={isShowingPrevious(query)}
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
      <UserAccessDialog target={access} onClose={() => setAccess(null)} />
      <DismissDialog target={dismiss} onClose={() => setDismiss(null)} />
    </>
  )
}
