/* «Состав центра» (PLT-CTR-060): разделы «Группы · N», «Ученики · N», «Сотрудники · N» с поиском по имени.
   Телефонов учеников в списке нет (BR-022). Только просмотр. */
import { ArrowLeft } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { FilterChip, SearchInput } from '@/global/components/filters'
import { Page } from '@/global/components/Page'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { UserStatusBadge } from '@/features/cabinet/UserStatusBadge'
import { PAGE_SIZE } from '@/lib/pager'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetCenterPeopleQuery, type PeopleGroup, type PeopleStaff, type PeopleStudent } from './api/centerPeopleApi'

const TABS = ['groups', 'students', 'staff'] as const

export function CenterPeople() {
  const { t } = useTranslation()
  const id = Number(useParams().centerId)
  const f = useUrlFilters({ tab: 'groups', q: '' }, { tab: TABS })
  const tab = f.values.tab as (typeof TABS)[number]
  const { data, error, refetch } = useGetCenterPeopleQuery(id, { skip: !id })
  const q = f.values.q.trim().toLowerCase()
  const match = (name: string) => !q || name.toLowerCase().includes(q)
  const groupName = Object.fromEntries((data?.groups ?? []).map(g => [g.id, g.name]))

  const groupCols: Column<PeopleGroup>[] = [
    { key: 'name', header: t('people.columns.group'), card: 'title', className: 'font-semibold text-heading', cell: g => g.name },
    { key: 'course', header: t('people.columns.course'), cell: g => g.course },
    { key: 'branch', header: t('people.columns.branch'), className: 'text-slate-600', cell: g => g.branch },
    { key: 'teacher', header: t('people.columns.teacher'), cell: g => g.teacher || '—' },
    { key: 'fill', header: t('people.columns.fill'), className: 'tabular-nums', cell: g => `${g.members} / ${g.capacity}` },
    { key: 'status', header: t('people.columns.status'), cell: g => <StatusBadge tone={g.status === 'active' ? 'emerald' : 'slate'}>{t(`groups.status.${g.status}`, { defaultValue: g.status })}</StatusBadge> },
  ]
  const studentCols: Column<PeopleStudent>[] = [
    { key: 'name', header: t('people.columns.student'), card: 'title', className: 'font-semibold text-heading', cell: s => s.name },
    { key: 'group', header: t('people.columns.group'), className: 'text-slate-600', cell: s => (s.groupId ? (groupName[s.groupId] ?? '—') : t('people.noGroup')) },
    { key: 'status', header: t('people.columns.status'), cell: s => <UserStatusBadge status={s.status} /> },
  ]
  const staffCols: Column<PeopleStaff>[] = [
    { key: 'name', header: t('people.columns.staff'), card: 'title', className: 'font-semibold text-heading', cell: s => s.name },
    { key: 'role', header: t('people.columns.role'), cell: s => t(`people.roles.${s.role}`, { defaultValue: s.role }) },
    { key: 'status', header: t('people.columns.status'), cell: s => <StatusBadge tone={s.status === 'active' ? 'emerald' : 'slate'}>{t(`people.staffStatus.${s.status}`, { defaultValue: s.status })}</StatusBadge> },
  ]

  const rows = {
    groups: (data?.groups ?? []).filter(g => match(g.name)),
    students: (data?.students ?? []).filter(s => match(s.name)),
    staff: (data?.staff ?? []).filter(s => match(s.name)),
  }
  const page = paginate<PeopleGroup | PeopleStudent | PeopleStaff>(rows[tab], f.page, PAGE_SIZE)
  const empty = { text: q ? t('people.emptyFiltered') : t(`people.empty.${tab}`), onReset: q ? () => f.reset(['q']) : undefined }

  return (
    <Page title={data ? t('people.title', { name: data.center.name }) : t('screens.platform.centerPeople')} subtitle={t('people.subtitle')}>
      <Link to="/platform/centers" className="inline-flex w-fit items-center gap-2 text-xs font-semibold text-slate-500 hover:text-brand">
        <ArrowLeft className="size-3.5" aria-hidden />
        {t('people.back')}
      </Link>
      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : (
        <Panel className="flex min-h-96 flex-col overflow-hidden">
          <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
            <div className="flex flex-wrap gap-2" role="group" aria-label={t('people.tabs')}>
              {TABS.map(x => (
                <FilterChip key={x} active={tab === x} onClick={() => f.set('tab', x)}>
                  {t('people.tabCount', { label: t(`people.sections.${x}`), count: data ? data[x].length : 0 })}
                </FilterChip>
              ))}
            </div>
            <SearchInput value={f.values.q} onChange={v => f.set('q', v)} placeholder={t('people.searchPlaceholder')} label={t('people.search')} />
          </div>
          <div className="flex-1">
            {tab === 'groups' && <DataTable data={data ? (page.items as PeopleGroup[]) : undefined} columns={groupCols} rowKey={g => g.id} rowLabel={g => g.name} empty={empty} />}
            {tab === 'students' && <DataTable data={data ? (page.items as PeopleStudent[]) : undefined} columns={studentCols} rowKey={s => s.id} rowLabel={s => s.name} empty={empty} />}
            {tab === 'staff' && <DataTable data={data ? (page.items as PeopleStaff[]) : undefined} columns={staffCols} rowKey={s => s.id} rowLabel={s => s.name} empty={empty} />}
          </div>
          {page.total > 0 && <Pager page={page.page} total={page.total} onPage={f.setPage} />}
        </Panel>
      )}
    </Page>
  )
}
