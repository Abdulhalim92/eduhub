/* Значение с задержкой: возвращает value только после того, как оно не менялось delay мс.
   Для полей, которые уходят в адрес или в запрос (поиск): не дёргать сервер на каждую букву. */
import { useEffect, useState } from 'react'

export function useDebounce<T>(value: T, delay = 300): T {
  const [debounced, setDebounced] = useState(value)
  useEffect(() => {
    const timer = setTimeout(() => setDebounced(value), delay)
    return () => clearTimeout(timer)
  }, [value, delay])
  return debounced
}
