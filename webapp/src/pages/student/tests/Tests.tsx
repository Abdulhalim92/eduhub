/* Тесты ученика (LRN-PRN-030): открытые тесты его группы и общие тесты центра с лучшим результатом, попытками и отметкой «Сдал / Не сдал»
   (BR-048); фильтр «Все / Не сданы / Сданы», по 10 на странице. */
import { ChevronRight } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { FilterChip } from '@/global/components/filters'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useMyTestsQuery } from '../api/studentApi'

const STATES = ['all', 'todo', 'done'] as const

export function Tests() {
  const { t } = useTranslation()
  const dates = useDates()
  const q = useMyTestsQuery()
  const filters = useUrlFilters({ state: 'all' }, { state: STATES })
  const state = filters.values.state

  const list = (q.data ?? []).filter(x => (state === 'all' ? true : state === 'done' ? x.submittedAt : !x.submittedAt))
  const view = paginate(list, filters.page, PAGE_SIZE)

  return (
    <Panel className="flex min-h-80 flex-col overflow-hidden">
      <div role="group" aria-label={t('student.tests.filter')} className="flex flex-wrap gap-2 border-b border-slate-100 px-4 py-3 sm:px-6">
        {STATES.map(s => (
          <FilterChip key={s} active={state === s} onClick={() => filters.set('state', s)}>
            {t(`student.tests.${s}`)}
          </FilterChip>
        ))}
      </div>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton cards />
      ) : view.total === 0 ? (
        <ListEmpty text={filters.isFiltered() ? t('student.tests.emptyFiltered') : t('student.tests.empty')} onReset={filters.isFiltered() ? () => filters.reset() : undefined} />
      ) : (
        <ul className="flex-1 divide-y divide-slate-100">
          {view.items.map(test => (
            <li key={test.id}>
              <Link to={`/student/tests/${test.id}`} className="flex min-h-16 items-center gap-3 px-4 py-3 transition hover:bg-slate-50 sm:px-6">
                <span className="min-w-0 flex-1">
                  <span className="block truncate text-sm font-semibold text-heading">{test.title}</span>
                  <span className="block text-[11px] text-slate-500">
                    {t('student.tests.questions', { count: test.questions })}
                    {test.maxAttempts !== 1 &&
                      ` · ${test.maxAttempts === 0 ? t('student.tests.attemptsUsed', { used: test.attemptsUsed }) : t('student.tests.attemptsOf', { used: test.attemptsUsed, total: test.maxAttempts })}`}
                    {test.submittedAt && ` · ${t('student.tests.submittedAt', { date: dates.date(test.submittedAt) })}`}
                  </span>
                </span>
                {test.submittedAt ? (
                  <StatusBadge tone={test.passed === null ? 'indigo' : test.passed ? 'emerald' : 'rose'}>{t('student.tests.passed', { score: test.scorePct ?? 0 })}</StatusBadge>
                ) : (
                  <StatusBadge tone="slate">{t('student.tests.notPassed')}</StatusBadge>
                )}
                <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
              </Link>
            </li>
          ))}
        </ul>
      )}
      <Pager page={view.page} total={view.total} onPage={filters.setPage} />
    </Panel>
  )
}
