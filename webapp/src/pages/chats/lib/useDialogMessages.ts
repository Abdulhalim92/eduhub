/* Лента сообщений диалога: последние при открытии, «Показать ранние» (before), новые — опросом (after) раз в POLL_MS,
   пока вкладка видна. Своё отправленное сообщение добавляется сразу из ответа сервера. Компонент перемонтируется
   по id диалога (key), поэтому ответы чужого диалога в ленту не попадают. */
import { useCallback, useEffect, useRef, useState } from 'react'
import { useLazyMessagesQuery } from '../api/chatApi'
import type { ChatMessage } from '../api/types'
import { mergeMessages } from './chat'

const POLL_MS = 5000

export function useDialogMessages(did: number, onNew: () => void) {
  const [items, setItems] = useState<ChatMessage[]>([])
  const [hasOlder, setHasOlder] = useState(false)
  const [state, setState] = useState<'loading' | 'ready' | 'error'>('loading')
  const [error, setError] = useState<unknown>(null)
  const [loadingOlder, setLoadingOlder] = useState(false)
  const [fetchPage] = useLazyMessagesQuery()
  const last = useRef(0)
  const onNewRef = useRef(onNew)
  useEffect(() => {
    onNewRef.current = onNew
  })

  const add = useCallback((more: ChatMessage[]) => {
    setItems(prev => {
      const next = mergeMessages(prev, more)
      last.current = next.at(-1)?.id ?? 0
      return next
    })
  }, [])

  // последние сообщения: при открытии и по «Повторить» (attempt); ответ после ухода с экрана отбрасывается
  const [attempt, setAttempt] = useState(0)
  useEffect(() => {
    let alive = true
    fetchPage({ did })
      .unwrap()
      .then(
        page => {
          if (!alive) return
          add(page.items ?? [])
          setHasOlder(page.hasMore)
          setState('ready')
          onNewRef.current()
        },
        e => {
          if (!alive) return
          setError(e)
          setState('error')
        },
      )
    return () => {
      alive = false
    }
  }, [did, fetchPage, add, attempt])

  useEffect(() => {
    if (state !== 'ready') return
    const id = window.setInterval(async () => {
      if (document.hidden) return
      try {
        const page = await fetchPage({ did, after: last.current || undefined }).unwrap()
        if ((page.items ?? []).some(m => m.id > last.current)) {
          add(page.items ?? [])
          if ((page.items ?? []).some(m => !m.mine)) onNewRef.current()
        }
      } catch {
        /* опрос молча повторится через POLL_MS */
      }
    }, POLL_MS)
    return () => window.clearInterval(id)
  }, [state, did, fetchPage, add])

  const loadOlder = async () => {
    if (!items[0]) return
    setLoadingOlder(true)
    try {
      const page = await fetchPage({ did, before: items[0].id }).unwrap()
      add(page.items ?? [])
      setHasOlder(page.hasMore)
    } finally {
      setLoadingOlder(false)
    }
  }

  const retry = () => {
    setState('loading')
    setAttempt(n => n + 1)
  }

  return { items, hasOlder, state, error, loadingOlder, loadOlder, retry, add }
}
