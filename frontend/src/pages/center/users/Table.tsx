/* Список пользователей: ФИО, телефон, роль, филиал, статус. Действия — только у учеников и только у действующего центра (BR-012):
   выдать доступ или сбросить пароль, заблокировать или вернуть доступ. Страницы — на сервере. */
import { Ban, BadgePercent, CircleCheck, KeyRound } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/components/Pager'
import { Person } from '@/components/Person'
import type { RowAction } from '@/components/RowActions'
import { DataTable } from '@/components/table/DataTable'
import type { Column } from '@/components/table/types'
import type { UserAccessTarget } from '@/features/access/api/types'
import { UserAccessDialog } from '@/features/access/UserAccessDialog'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { StudentDiscountsDialog, type DiscountTarget } from '@/features/discounts/StudentDiscountsDialog'
import type { CenterUser } from './api/types'
import { UserStatusBadge } from '@/features/cabinet/UserStatusBadge'
import { StatusDialog, type StatusTarget } from './components/StatusDialog'
import { useUsers, type UsersFilters } from './use-users-filters'

export function Table({ filters: f }: { filters: UsersFilters }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const query = useUsers(f)
  const data = query.data
  const [access, setAccess] = useState<UserAccessTarget | null>(null)
  const [status, setStatus] = useState<StatusTarget | null>(null)
  const [discounts, setDiscounts] = useState<DiscountTarget | null>(null)
  const writable = center?.status === 'active'

  const columns: Column<CenterUser>[] = [
    { key: 'name', header: t('users.columns.name'), card: 'title', cell: u => <Person name={u.name} /> },
    { key: 'phone', header: t('users.columns.phone'), className: 'tabular-nums text-slate-600', cell: u => u.phone },
    { key: 'role', header: t('users.columns.role'), cell: u => u.roleLabel },
    { key: 'branch', header: t('users.columns.branch'), className: 'text-slate-500', cell: u => u.branch || '—' },
    { key: 'status', header: t('users.columns.status'), cell: u => <UserStatusBadge status={u.status} /> },
  ]

  const actions = (u: CenterUser): RowAction[] => {
    if (u.kind !== 'student' || !writable || !center) return []
    const target = { centerId: center.id, id: u.id, name: u.name }
    return [
      {
        label: u.hasAccess ? t('users.menu.reset') : t('users.menu.issue'),
        hint: u.hasAccess ? t('users.menu.resetHint') : t('users.menu.issueHint'),
        icon: KeyRound,
        onSelect: () => setAccess({ ...target, kind: 'student', hasAccess: u.hasAccess }),
      },
      { label: t('discounts.student.menu'), hint: t('discounts.student.menuHint'), icon: BadgePercent, onSelect: () => setDiscounts({ centerId: center.id, studentId: u.id, name: u.name }) },
      u.status === 'active'
        ? { label: t('users.menu.block'), hint: t('users.menu.blockHint'), icon: Ban, onSelect: () => setStatus({ ...target, status: 'blocked' }) }
        : { label: t('users.menu.unblock'), hint: t('users.menu.unblockHint'), icon: CircleCheck, onSelect: () => setStatus({ ...target, status: 'active' }) },
    ]
  }

  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data?.items}
          columns={columns}
          rowKey={u => u.key}
          rowLabel={u => u.name}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: f.isFiltered() ? t('users.emptyFiltered') : t('users.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          actions={writable ? actions : undefined}
          refreshing={isShowingPrevious(query)}
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
      <UserAccessDialog target={access} onClose={() => setAccess(null)} />
      <StatusDialog target={status} onClose={() => setStatus(null)} />
      <StudentDiscountsDialog target={discounts} onClose={() => setDiscounts(null)} />
    </>
  )
}
