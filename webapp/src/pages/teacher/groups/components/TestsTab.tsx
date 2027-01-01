/* Тесты группы: название, «Экзамен», срок, сколько сдали и средний результат; «Новый тест» открывает конструктор. */
import { ChevronRight, Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useGroupTestsQuery } from '../../api/teacherApi'

export function TestsTab({ groupId, members }: { groupId: number; members: number }) {
  const { t } = useTranslation()
  const dates = useDates()
  const tests = useGroupTestsQuery(groupId)
  const [page, setPage] = useState(1)
  const items = [...(tests.data ?? [])].sort((a, b) => b.id - a.id)

  return (
    <div className="flex flex-col gap-3">
      <Button asChild size="lg" className="self-stretch sm:self-start">
        <Link to={`/teacher/tests/new?groupId=${groupId}`}>
          <Plus className="size-4" aria-hidden />
          {t('teacher.tests.new')}
        </Link>
      </Button>
      <Panel className="overflow-hidden">
        {tests.error && !tests.data ? (
          <QueryError error={tests.error} onRetry={() => tests.refetch()} />
        ) : !tests.data ? (
          <ListSkeleton />
        ) : items.length === 0 ? (
          <ListEmpty text={t('teacher.tests.empty')} />
        ) : (
          <>
            <ul className="divide-y divide-slate-100">
              {items.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(x => (
                <li key={x.id}>
                  <Link to={`/teacher/tests/${x.id}`} className="flex items-center gap-3 px-4 py-3 transition hover:bg-slate-50 sm:px-5">
                    <div className="min-w-0 flex-1">
                      <div className="flex items-center gap-2">
                        <span className="truncate text-sm font-semibold text-heading">{x.title}</span>
                        {x.isExam && <StatusBadge tone="indigo">{t('teacher.tests.exam')}</StatusBadge>}
                      </div>
                      <div className="mt-0.5 text-[11px] text-slate-500">
                        {t('teacher.tests.questions', { count: x.questions?.length ?? 0 })}
                        {x.deadline && ` · ${t('teacher.tests.until', { date: dates.dateTime(x.deadline) })}`}
                      </div>
                      <div className="mt-0.5 text-[11px] text-slate-600">
                        {t('teacher.tests.submitted', { submitted: x.submitted, members })}
                        {x.submitted > 0 && ` · ${t('teacher.tests.avg', { pct: x.avgPct })}`}
                      </div>
                    </div>
                    <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                  </Link>
                </li>
              ))}
            </ul>
            <Pager page={page} total={items.length} onPage={setPage} />
          </>
        )}
      </Panel>
    </div>
  )
}
