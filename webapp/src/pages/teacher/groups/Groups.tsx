/* Группы преподавателя (LRN-TCH-010): карточки с курсом, расписанием, филиалом и числом учеников; поиск по названию и курсу,
   страницы по 10. Карточка ведёт в группу. */
import { ChevronRight, Users } from 'lucide-react'
import { useMemo, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { SearchInput } from '@/global/components/filters'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useTeacherGroupsQuery } from '../api/teacherApi'
import { scheduleLabel } from '../lib/weekdays'

export function Groups() {
  const { t } = useTranslation()
  const dates = useDates()
  const groups = useTeacherGroupsQuery()
  const [query, setQuery] = useState('')
  const [page, setPage] = useState(1)

  const filtered = useMemo(() => {
    const q = query.toLowerCase()
    return (groups.data ?? []).filter(g => !q || g.name.toLowerCase().includes(q) || g.courseTitle.toLowerCase().includes(q))
  }, [groups.data, query])
  const shown = filtered.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE)

  return (
    <div className="flex flex-col gap-4">
      <SearchInput
        value={query}
        onChange={v => {
          setQuery(v)
          setPage(1)
        }}
        label={t('teacher.groups.search')}
        placeholder={t('teacher.groups.search')}
      />
      <Panel className="overflow-hidden">
        {groups.error && !groups.data ? (
          <QueryError error={groups.error} onRetry={() => groups.refetch()} />
        ) : !groups.data ? (
          <ListSkeleton cards />
        ) : filtered.length === 0 ? (
          <ListEmpty text={query ? t('teacher.groups.notFound') : t('teacher.groups.empty')} onReset={query ? () => setQuery('') : undefined} />
        ) : (
          <>
            <ul className="divide-y divide-slate-100">
              {shown.map(g => (
                <li key={g.id}>
                  <Link to={`/teacher/groups/${g.id}`} className="flex items-center gap-3 px-4 py-3.5 transition hover:bg-slate-50 sm:px-5">
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-sm font-semibold text-heading">{g.name}</div>
                      <div className="truncate text-[11px] text-slate-500">{g.courseTitle || g.course || t('teacher.groups.noCourse')}</div>
                      <div className="mt-1 truncate text-[11px] text-slate-500">
                        {scheduleLabel(dates, g.days, g.startTime)} · {g.branch}
                      </div>
                    </div>
                    <span className="flex shrink-0 items-center gap-1 text-xs font-semibold text-slate-600" aria-label={t('teacher.day.students', { count: g.members })}>
                      <Users className="size-3.5" aria-hidden />
                      {g.members}
                    </span>
                    <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                  </Link>
                </li>
              ))}
            </ul>
            <Pager page={page} total={filtered.length} onPage={setPage} />
          </>
        )}
      </Panel>
    </div>
  )
}
