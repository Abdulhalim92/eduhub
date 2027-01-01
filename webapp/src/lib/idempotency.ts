/* Ключ идемпотентности мутации с деньгами или баллами (заголовок Idempotency-Key).
   Создаётся при открытии формы и живёт, пока форма открыта: повтор после сетевой ошибки уходит с тем же ключом, и сервер
   возвращает прежний результат, а не проводит операцию второй раз. После успеха или отмены — новый ключ. */
import { useCallback, useRef, useState } from 'react'

const newKey = () => crypto.randomUUID()

export function useIdempotencyKey() {
  const [key, setKey] = useState(newKey)
  /** Вызвать после успешной операции или отмены формы. */
  const renew = useCallback(() => setKey(newKey()), [])
  return { key, renew }
}

/** Заголовок для запроса RTK Query: `headers: idempotencyHeader(key)`. */
export const idempotencyHeader = (key: string) => ({ 'Idempotency-Key': key })

/** Ключ по содержимому запроса: тот же запрос (повтор после сетевой ошибки) уходит с прежним ключом, изменённый —
    с новым, иначе сервер вернул бы результат первого запроса с прежними данными. reset — после успеха. */
export function usePayloadIdempotency() {
  const last = useRef<{ payload: string; key: string } | null>(null)
  const keyFor = useCallback((payload: unknown) => {
    const json = JSON.stringify(payload)
    if (last.current?.payload !== json) last.current = { payload: json, key: newKey() }
    return last.current.key
  }, [])
  const reset = useCallback(() => {
    last.current = null
  }, [])
  return { keyFor, reset }
}
