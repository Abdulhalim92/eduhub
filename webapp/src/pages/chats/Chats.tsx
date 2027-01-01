/* Раздел «Чаты» (LRN-CHT-010, BR-049): диалоги с непрочитанными выше, поиск по имени, «Только непрочитанные», по 10;
   список обновляется опросом раз в 15 секунд. «Новый чат» — выбор собеседника с общим центром. Общий для всех ролей:
   base — адрес раздела роли (/teacher/chats). */
import { ChevronRight, Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'
import { FilterChip, SearchInput } from '@/global/components/filters'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useDialogsQuery } from './api/chatApi'
import { Avatar } from './components/Avatar'
import { ContactPicker } from './components/ContactPicker'
import { filterDialogs, isSameDay, timeOf } from './lib/chat'

export function Chats({ base }: { base: string }) {
  const { t } = useTranslation()
  const dates = useDates()
  const q = useDialogsQuery(undefined, { pollingInterval: 15_000, skipPollingIfUnfocused: true })
  const filters = useUrlFilters({ q: '', unread: '' }, { unread: ['1'] })
  const [picking, setPicking] = useState(false)
  const unreadOnly = filters.values.unread === '1'
  const view = paginate(filterDialogs(q.data ?? [], filters.values.q, unreadOnly), filters.page, PAGE_SIZE)
  const searching = filters.isFiltered()
  // «сегодня» для подписи времени: фиксируется при открытии экрана
  const [now] = useState(() => new Date())

  return (
    <div className="flex flex-col gap-4">
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center">
        <div className="flex-1">
          <SearchInput value={filters.values.q} onChange={v => filters.set('q', v)} label={t('chats.search')} placeholder={t('chats.search')} />
        </div>
        <Button size="lg" onClick={() => setPicking(true)}>
          <Plus className="size-4" aria-hidden />
          {t('chats.new')}
        </Button>
      </div>
      <div className="flex flex-wrap gap-2">
        <FilterChip active={unreadOnly} onClick={() => filters.set('unread', unreadOnly ? '' : '1')}>
          {t('chats.unreadOnly')}
        </FilterChip>
      </div>
      <Panel className="overflow-hidden">
        {q.error && !q.data ? (
          <QueryError error={q.error} onRetry={() => q.refetch()} />
        ) : !q.data ? (
          <ListSkeleton />
        ) : view.total === 0 ? (
          <ListEmpty text={searching ? t('chats.notFound') : t('chats.empty')} onReset={searching ? () => filters.reset() : undefined} />
        ) : (
          <>
            <ul className="divide-y divide-slate-100">
              {view.items.map(d => (
                <li key={d.id}>
                  <Link to={`${base}/${d.id}`} className="flex items-center gap-3 px-4 py-3 transition hover:bg-slate-50 sm:px-5">
                    <Avatar name={d.peer.name} url={d.peer.avatarUrl} />
                    <div className="min-w-0 flex-1">
                      <div className="flex items-baseline justify-between gap-2">
                        <span className={d.unread > 0 ? 'truncate text-sm font-bold text-heading' : 'truncate text-sm font-semibold text-heading'}>{d.peer.name}</span>
                        {d.lastMessage && (
                          <span className="shrink-0 text-[11px] text-slate-500">
                            {isSameDay(d.lastMessage.createdAt, now) ? timeOf(d.lastMessage.createdAt) : dates.dayMonth(new Date(d.lastMessage.createdAt))}
                          </span>
                        )}
                      </div>
                      <div className="mt-0.5 flex items-center gap-2">
                        <span className={d.unread > 0 ? 'min-w-0 flex-1 truncate text-xs text-heading' : 'min-w-0 flex-1 truncate text-xs text-slate-500'}>
                          {d.lastMessage ? `${d.lastMessage.mine ? `${t('chats.you')}: ` : ''}${d.lastMessage.text}` : t('chats.noMessages')}
                        </span>
                        {d.unread > 0 && (
                          <span className="shrink-0 rounded-full bg-brand px-1.5 py-0.5 text-[10px] font-bold text-white" aria-label={t('chats.unreadCount', { count: d.unread })}>
                            {d.unread}
                          </span>
                        )}
                      </div>
                    </div>
                    <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                  </Link>
                </li>
              ))}
            </ul>
            <Pager page={view.page} total={view.total} onPage={filters.setPage} />
          </>
        )}
      </Panel>
      {picking && <ContactPicker base={base} onClose={() => setPicking(false)} />}
    </div>
  )
}
