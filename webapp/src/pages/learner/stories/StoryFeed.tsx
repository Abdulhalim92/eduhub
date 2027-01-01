/* Лента историй урока ученика и родителя (LRN-TCH-060): текст преподавателя о проведённом занятии группы, новые сверху,
   по 10 на странице (страница — с сервера и в адресе). Реакция — одна на историю от аккаунта: нажатие ставит или меняет её,
   повторное нажатие той же — снимает. Счётчики приходят в ответе сервера. */
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { parseDay, useDates } from '@/lib/dates'
import { cn } from '@/lib/utils'
import { EMOJI, REACTIONS, type ReactAction, type Reaction, type StoriesPage, type Story } from './types'

type Q = { data?: StoriesPage; error?: unknown; refetch: () => unknown }

export function StoryFeed({ q, page, onPage, action }: { q: Q; page: number; onPage: (p: number) => void; action: ReactAction }) {
  const { t } = useTranslation()
  return (
    <Panel className="flex min-h-64 flex-col overflow-hidden">
      <p className="border-b border-slate-100 px-4 py-3 text-[11px] text-slate-500 sm:px-6">{t('stories.hint')}</p>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton cards />
      ) : q.data.items.length === 0 ? (
        <ListEmpty text={q.data.total > 0 ? t('stories.pageEmpty') : t('stories.empty')} onReset={q.data.total > 0 ? () => onPage(1) : undefined} />
      ) : (
        <ul className="flex-1 divide-y divide-slate-100">
          {q.data.items.map(s => (
            <StoryItem key={s.id} story={s} action={action} />
          ))}
        </ul>
      )}
      <Pager page={page} total={q.data?.total ?? 0} onPage={onPage} />
    </Panel>
  )
}

function StoryItem({ story: s, action }: { story: Story; action: ReactAction }) {
  const { t } = useTranslation()
  const dates = useDates()
  const busy = action.busyId === s.id

  const toggle = async (r: Reaction) => {
    try {
      await action.react(s.id, s.myReaction === r ? null : r)
    } catch (e) {
      toast.error(errorMessage(e, t('stories.reactError')))
    }
  }

  return (
    <li className="flex flex-col gap-2.5 px-4 py-4 sm:px-6">
      <div className="flex flex-wrap items-baseline justify-between gap-x-3 gap-y-0.5">
        <span className="text-sm font-bold text-heading first-letter:uppercase">{dates.weekdayDay(parseDay(s.lessonDate))}</span>
        <span className="text-[11px] text-slate-500">{t('stories.meta', { group: s.groupName, teacher: s.teacherName })}</span>
      </div>
      <p className="text-sm whitespace-pre-line text-slate-700">{s.text}</p>
      <div role="group" aria-label={t('stories.reactions')} className="flex flex-wrap gap-1.5">
        {REACTIONS.map(r => {
          const n = s.reactions?.[r] ?? 0
          const mine = s.myReaction === r
          return (
            <button
              key={r}
              type="button"
              disabled={busy}
              aria-pressed={mine}
              aria-label={t('stories.reactionLabel', { name: t(`stories.reaction.${r}`), n })}
              onClick={() => toggle(r)}
              className={cn(
                'flex h-9 min-w-11 items-center justify-center gap-1 rounded-full border px-2.5 text-xs font-semibold transition disabled:opacity-60',
                mine ? 'border-brand bg-brand-subtle text-brand' : 'border-slate-200 text-slate-600 hover:border-brand/40',
              )}
            >
              <span aria-hidden>{EMOJI[r]}</span>
              {n > 0 && <span className="tabular-nums">{n}</span>}
            </button>
          )
        })}
      </div>
    </li>
  )
}
