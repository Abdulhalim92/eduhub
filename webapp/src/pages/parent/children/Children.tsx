/* «Дети» (LRN-PRN-010): все дети родителя — группа, курс, центр, статус. Нажатие выбирает ребёнка и открывает его главную;
   «Профиль» — имя и фото ребёнка в профиле семьи (SYS-ACC-050, BR-050). */
import { ChevronRight, UserPen } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { PAGE_SIZE } from '@/lib/pager'
import { useMyChildrenQuery } from '../api/parentApi'

export function Children() {
  const { t } = useTranslation()
  const q = useMyChildrenQuery()
  const [page, setPage] = useState(1)
  const list = [...(q.data ?? [])].sort((a, b) => a.name.localeCompare(b.name) || a.studentId - b.studentId)

  return (
    <Panel className="overflow-hidden">
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton />
      ) : list.length === 0 ? (
        <ListEmpty text={t('parent.noChildren')} />
      ) : (
        <>
        <ul className="divide-y divide-slate-100">
          {list.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(c => (
            <li key={c.studentId} className="flex items-center">
              <Link to={`/parent?child=${c.studentId}`} className="flex min-w-0 flex-1 items-center gap-3 py-3.5 pl-4 transition hover:bg-slate-50 sm:pl-5">
                <span className="grid size-10 shrink-0 place-items-center rounded-full bg-brand-light text-sm font-bold text-brand" aria-hidden>
                  {c.name
                    .split(' ')
                    .map(w => w[0])
                    .slice(0, 2)
                    .join('')}
                </span>
                <div className="min-w-0 flex-1">
                  <div className="flex items-center gap-2">
                    <span className="truncate text-sm font-semibold text-heading">{c.name}</span>
                    {c.status !== 'active' && <StatusBadge tone="rose">{t('parent.blocked')}</StatusBadge>}
                  </div>
                  <div className="mt-0.5 truncate text-[11px] text-slate-500">{c.group ? `${c.group.name} · ${c.group.course}` : t('parent.noGroupShort')}</div>
                  <div className="truncate text-[11px] text-slate-500">{c.centerName}</div>
                </div>
                <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
              </Link>
              <Link
                to={`/parent/children/${c.studentId}/profile`}
                aria-label={t('parent.childProfile.open', { name: c.name })}
                className="mx-2 flex size-11 shrink-0 items-center justify-center rounded-full text-brand hover:bg-brand-subtle sm:mx-3"
              >
                <UserPen className="size-5" aria-hidden />
              </Link>
            </li>
          ))}
        </ul>
        <Pager page={page} total={list.length} onPage={setPage} />
        </>
      )}
    </Panel>
  )
}
