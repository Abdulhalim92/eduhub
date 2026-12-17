/* Список групп: название (ссылка на страницу группы), курс, филиал, преподаватель, дни и время, места, статус. Действия: открыть, изменить. */
import { ExternalLink, SlidersHorizontal } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate } from 'react-router'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import type { RowAction } from '@/global/components/RowActions'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import type { Group } from './api/types'
import { Fill, GroupStatusBadge, When } from './components/cells'
import { GroupFormDialog } from './components/GroupFormDialog'
import { groupUrl } from '@/features/cabinet/group-url'
import { useGroups, type GroupsFilters } from './use-groups-filters'

export function Table({ filters: f }: { filters: GroupsFilters }) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const { center, search } = useCabinet()
  const query = useGroups(f)
  const data = query.data
  const [edit, setEdit] = useState<Group | null>(null)

  const columns: Column<Group>[] = [
    {
      key: 'name',
      header: t('groups.columns.name'),
      card: 'title',
      className: 'min-w-44 whitespace-normal!',
      cell: g => (
        <Link to={groupUrl(g.id, search)} className="font-semibold text-heading hover:text-brand">
          {g.name}
        </Link>
      ),
    },
    { key: 'course', header: t('groups.columns.course'), cell: g => g.course },
    { key: 'branch', header: t('groups.columns.branch'), cell: g => g.branch },
    { key: 'teacher', header: t('groups.columns.teacher'), cell: g => g.teacher },
    { key: 'when', header: t('groups.columns.when'), cell: g => <When g={g} /> },
    { key: 'fill', header: t('groups.columns.fill'), cell: g => <Fill g={g} /> },
    { key: 'status', header: t('groups.columns.status'), cell: g => <GroupStatusBadge status={g.status} /> },
  ]

  const actions = (g: Group): RowAction[] => [
    { label: t('groups.menu.open'), icon: ExternalLink, onSelect: () => navigate(groupUrl(g.id, search)) },
    ...(center?.status === 'active' ? [{ label: t('groups.menu.edit'), icon: SlidersHorizontal, onSelect: () => setEdit(g) }] : []),
  ]

  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data?.items}
          columns={columns}
          rowKey={g => g.id}
          rowLabel={g => g.name}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: f.isFiltered() ? t('groups.emptyFiltered') : t('groups.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          actions={actions}
          refreshing={isShowingPrevious(query)}
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
      {center && data && <GroupFormDialog open={!!edit} centerId={center.id} options={data.options} group={edit ?? undefined} onClose={() => setEdit(null)} />}
    </>
  )
}
