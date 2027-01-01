/* Список ДЗ ученика или ребёнка: фильтр «Все / Сделать / На проверке / Проверено» (?show=&page=). Фильтр, порядок
   (сначала несданные с ближним сроком), счётчики и страницы по 10 считает сервер. Строка открывает карточку задания. */
import { ChevronRight } from 'lucide-react'
import { useEffect, useState } from 'react'
import { useTranslation } from 'react-i18next'
import { FilterChip } from '@/global/components/filters'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { groupOf, HW_FILTERS, isOverdue, STATUS_TONE, type HwFilter } from './lib'
import { ResultText } from './ResultText'
import type { HomeworkListArgs, LearnerHomework, LearnerHomeworkPage } from './types'

type ListQuery = { data?: LearnerHomeworkPage; error?: unknown; isFetching: boolean; refetch: () => unknown }
type Props = { useList: (args: HomeworkListArgs) => ListQuery; onOpen: (h: LearnerHomework) => void; emptyText: string }

export function HomeworkList({ useList, onOpen, emptyText }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const filters = useUrlFilters({ show: 'all' }, { show: HW_FILTERS })
  const show = filters.values.show as HwFilter
  const [now] = useState(() => new Date())
  const q = useList({ show, page: filters.page })
  const items = q.data?.items
  const counts = q.data?.counts
  const total = q.data?.total ?? 0
  const lastPage = Math.max(1, Math.ceil(total / 10))
  // после сдачи задание уходит в другой раздел: если текущая страница опустела, показать последнюю непустую
  const { page, setPage } = filters
  useEffect(() => {
    if (q.data && page > lastPage) setPage(lastPage)
  }, [q.data, page, lastPage, setPage])

  return (
    <Panel className="flex min-h-64 flex-col overflow-hidden">
      <div role="group" aria-label={t('homework.filter')} className="flex flex-wrap gap-2 border-b border-slate-100 px-4 py-3 sm:px-5">
        {HW_FILTERS.map(f => (
          <FilterChip key={f} active={show === f} onClick={() => filters.set('show', f)}>
            {counts ? t(`homework.filters.${f}`, { count: counts[f] }) : t(`homework.filterNames.${f}`)}
          </FilterChip>
        ))}
      </div>
      {q.error && !items ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !items ? (
        <ListSkeleton />
      ) : items.length === 0 ? (
        <ListEmpty text={show === 'all' || !counts?.all ? emptyText : t('homework.filterEmpty')} onReset={show !== 'all' && counts?.all ? () => filters.reset() : undefined} />
      ) : (
        <ul className={`flex-1 divide-y divide-slate-100 transition-opacity ${q.isFetching ? 'opacity-60' : ''}`}>
          {items.map(h => {
            const status = h.my?.status ?? 'not_submitted'
            const overdue = groupOf(h) === 'todo' && h.mode === 'online' && isOverdue(h, now)
            return (
              <li key={h.id}>
                <button type="button" onClick={() => onOpen(h)} className="flex w-full items-center gap-3 px-4 py-3 text-left transition hover:bg-slate-50 sm:px-5">
                  <div className="min-w-0 flex-1">
                    <div className="truncate text-sm font-semibold text-heading">{h.title}</div>
                    <div className="mt-0.5 flex flex-wrap items-center gap-x-2 text-[11px] text-slate-500">
                      <span>{t(`homework.mode.${h.mode}`)}</span>
                      {h.deadline && <span className={overdue ? 'font-semibold text-rose-600' : undefined}>{t('homework.until', { date: dates.dateTime(h.deadline) })}</span>}
                      <ResultText h={h} className="font-semibold text-heading" />
                    </div>
                  </div>
                  <StatusBadge tone={STATUS_TONE[status]}>{t(`homework.status.${status}`)}</StatusBadge>
                  <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                </button>
              </li>
            )
          })}
        </ul>
      )}
      <Pager page={page} total={total} onPage={setPage} />
    </Panel>
  )
}
