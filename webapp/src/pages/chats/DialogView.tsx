/* Диалог (LRN-CHT-010, BR-049): сообщения по дням, «Показать ранние», новые — опросом; открытие и новые входящие
   отмечают диалог прочитанным. Отправка — только текст до 4000 знаков, Enter отправляет, Shift+Enter — новая строка;
   повтор после сетевой ошибки уходит с тем же Idempotency-Key. У преподавателя над полем — быстрые ответы: фраза
   подставляется в поле, отправляет её сам преподаватель. Ошибки сервера (нет общего центра, частые сообщения) — тостом. */
import { ChevronLeft, SendHorizontal } from 'lucide-react'
import { Fragment, useEffect, useLayoutEffect, useRef, useState, type FormEvent, type KeyboardEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useLocation, useParams } from 'react-router'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { useDates } from '@/lib/dates'
import { useIdempotencyKey } from '@/lib/idempotency'
import { cn } from '@/lib/utils'
import { useDialogsQuery, useMarkReadMutation, useSendMutation } from './api/chatApi'
import type { Peer } from './api/types'
import { Avatar } from './components/Avatar'
import { isSameDay, MESSAGE_MAX, textOk, timeOf } from './lib/chat'
import { useDialogMessages } from './lib/useDialogMessages'

const QUICK = ['materials', 'homework', 'goodWork', 'grade'] as const

function Thread({ did, base, quick }: { did: number; base: string; quick: boolean }) {
  const { t } = useTranslation()
  const dates = useDates()
  const dialogs = useDialogsQuery()
  const passed = (useLocation().state as { peer?: Peer } | null)?.peer
  const peer = dialogs.data?.find(d => d.id === did)?.peer ?? passed
  const [markRead] = useMarkReadMutation()
  const feed = useDialogMessages(did, () => void markRead(did))
  const [text, setText] = useState('')
  const [send, { isLoading: sending }] = useSendMutation()
  const { key, renew } = useIdempotencyKey()
  const scroller = useRef<HTMLDivElement>(null)
  const stick = useRef(true)
  const prevFirst = useRef<number | undefined>(undefined)
  const prevHeight = useRef(0)

  // новые снизу — прокрутка вниз, если читатель и так был внизу; ранние сверху — позиция сохраняется
  useLayoutEffect(() => {
    const el = scroller.current
    if (!el) return
    const first = feed.items[0]?.id
    if (prevFirst.current !== undefined && first !== undefined && first < prevFirst.current) el.scrollTop += el.scrollHeight - prevHeight.current
    else if (stick.current) el.scrollTop = el.scrollHeight
    prevFirst.current = first
    prevHeight.current = el.scrollHeight
  }, [feed.items])

  useEffect(() => {
    const el = scroller.current
    if (!el) return
    const onScroll = () => {
      stick.current = el.scrollHeight - el.scrollTop - el.clientHeight < 80
    }
    el.addEventListener('scroll', onScroll)
    return () => el.removeEventListener('scroll', onScroll)
  }, [])

  const submit = async (e?: FormEvent) => {
    e?.preventDefault()
    if (!textOk(text) || sending) return
    try {
      const m = await send({ did, text: text.trim(), key }).unwrap()
      stick.current = true
      feed.add([m])
      setText('')
      renew()
    } catch (err) {
      toast.error(errorMessage(err, t('chats.sendError')))
    }
  }

  const onKey = (e: KeyboardEvent<HTMLTextAreaElement>) => {
    if (e.key === 'Enter' && !e.shiftKey && !e.nativeEvent.isComposing) {
      e.preventDefault()
      void submit()
    }
  }

  const older = async () => {
    try {
      await feed.loadOlder()
    } catch (err) {
      toast.error(errorMessage(err, t('chats.loadError')))
    }
  }

  const length = [...text.trim()].length
  return (
    <div className="flex h-[calc(100dvh-11rem)] min-h-96 flex-col gap-3 lg:h-[calc(100dvh-8.5rem)]">
      <div className="flex items-center gap-3">
        <Link to={base} aria-label={t('chats.back')} className="flex size-9 items-center justify-center rounded-full text-brand hover:bg-white">
          <ChevronLeft className="size-5" aria-hidden />
        </Link>
        {peer && <Avatar name={peer.name} url={peer.avatarUrl} className="size-9" />}
        <h1 className="min-w-0 flex-1 truncate text-base font-extrabold text-heading">{peer?.name ?? t('chats.dialog')}</h1>
      </div>
      <Panel className="flex min-h-0 flex-1 flex-col overflow-hidden">
        <div ref={scroller} className="flex min-h-0 flex-1 flex-col gap-1.5 overflow-y-auto px-3 py-3 sm:px-5" aria-live="polite" aria-relevant="additions">
          {feed.state === 'loading' && feed.items.length === 0 ? (
            <div className="m-auto text-sm text-slate-500" aria-busy>
              {t('chats.loading')}
            </div>
          ) : feed.state === 'error' && feed.items.length === 0 ? (
            <div className="m-auto flex flex-col items-center gap-2 text-center text-sm text-slate-500">
              {errorMessage(feed.error, t('chats.loadError'))}
              <Button size="sm" variant="outline" onClick={feed.retry}>
                {t('chats.retry')}
              </Button>
            </div>
          ) : feed.items.length === 0 ? (
            <p className="m-auto text-sm text-slate-500">{t('chats.firstMessage')}</p>
          ) : (
            <>
              {feed.hasOlder && (
                <Button size="sm" variant="ghost" className="self-center" onClick={older} disabled={feed.loadingOlder}>
                  {feed.loadingOlder ? t('chats.loading') : t('chats.older')}
                </Button>
              )}
              {feed.items.map((m, i) => {
                const prev = feed.items[i - 1]
                const newDay = !prev || !isSameDay(m.createdAt, new Date(prev.createdAt))
                return (
                  <Fragment key={m.id}>
                    {newDay && <div className="my-2 self-center rounded-full bg-slate-100 px-2.5 py-0.5 text-[11px] font-semibold text-slate-500">{dates.dayMonth(new Date(m.createdAt))}</div>}
                    <div className={cn('max-w-[85%] rounded-2xl px-3 py-2 text-sm sm:max-w-[70%]', m.mine ? 'self-end rounded-br-md bg-brand text-white' : 'self-start rounded-bl-md bg-slate-100 text-heading')}>
                      <p className="break-words whitespace-pre-line">{m.text}</p>
                      <p className={cn('mt-0.5 text-right text-[10px]', m.mine ? 'text-white/70' : 'text-slate-500')}>
                        <span className="sr-only">{m.mine ? t('chats.you') : (peer?.name ?? '')}, </span>
                        {timeOf(m.createdAt)}
                      </p>
                    </div>
                  </Fragment>
                )
              })}
            </>
          )}
        </div>
        {quick && feed.state === 'ready' && (
          <div role="group" aria-label={t('chats.quick.label')} className="flex gap-2 overflow-x-auto border-t border-slate-100 px-2 pt-2 sm:px-3">
            {QUICK.map(k => (
              <button
                key={k}
                type="button"
                onClick={() => {
                  setText(t(`chats.quick.${k}`))
                  document.getElementById('chat-text')?.focus()
                }}
                className="shrink-0 rounded-full border border-slate-200 bg-white px-3 py-1 text-xs font-medium text-slate-600 hover:border-brand hover:text-brand"
              >
                {t(`chats.quick.${k}`)}
              </button>
            ))}
          </div>
        )}
        <form onSubmit={submit} className={cn('flex items-end gap-2 p-2 sm:p-3', !(quick && feed.state === 'ready') && 'border-t border-slate-100')}>
          <label htmlFor="chat-text" className="sr-only">
            {t('chats.message')}
          </label>
          <textarea
            id="chat-text"
            value={text}
            onChange={e => setText(e.target.value)}
            onKeyDown={onKey}
            rows={1}
            maxLength={MESSAGE_MAX}
            placeholder={t('chats.placeholder')}
            disabled={feed.state !== 'ready'}
            className="max-h-32 min-h-11 flex-1 resize-none rounded-xl border border-slate-200 bg-white px-3 py-2.5 text-sm text-heading outline-none focus:border-brand focus:ring-2 focus:ring-brand/20 disabled:opacity-60"
          />
          <Button type="submit" size="icon" className="size-11 shrink-0" aria-label={t('chats.send')} disabled={!textOk(text) || sending || feed.state !== 'ready'}>
            <SendHorizontal className="size-5" aria-hidden />
          </Button>
        </form>
        {length > MESSAGE_MAX - 200 && <p className="px-3 pb-2 text-right text-[11px] text-slate-500">{t('chats.counter', { n: length, max: MESSAGE_MAX })}</p>}
      </Panel>
    </div>
  )
}

/** quick — быстрые ответы над полем ввода (кабинет преподавателя). */
export function DialogView({ base, quick = false }: { base: string; quick?: boolean }) {
  const did = Number(useParams().did)
  if (!Number.isInteger(did) || did <= 0) return null
  // смена диалога — новая лента: ответы прежнего диалога не попадут в новый
  return <Thread key={did} did={did} base={base} quick={quick} />
}
