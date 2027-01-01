/* Выбранный ребёнок родителя: ?child=<sid> в адресе (ссылку можно отправить), иначе последний выбор в этой вкладке браузера,
   иначе первый ребёнок. sid, которого нет среди детей родителя, — «Ребёнок не найден», а не тихая подмена другим ребёнком. */
import { createContext, useContext } from 'react'
import { useSearchParams } from 'react-router'
import type { Child } from '../api/types'

const STORE = 'liniya.parent.child'

const readStored = () => {
  try {
    return sessionStorage.getItem(STORE)
  } catch {
    return null
  }
}

/** Ребёнок из адреса или по умолчанию. notFound — в адресе sid, которого нет в списке. */
export function pickChild(list: Child[], fromUrl: string | null, stored: string | null): { child?: Child; notFound: boolean } {
  if (fromUrl !== null) {
    const child = list.find(c => String(c.studentId) === fromUrl)
    return { child, notFound: !child }
  }
  return { child: list.find(c => String(c.studentId) === stored) ?? list[0], notFound: false }
}

export function useChildParam(list: Child[] | undefined) {
  const [params, setParams] = useSearchParams()
  const picked = list ? pickChild(list, params.get('child'), readStored()) : { child: undefined, notFound: false }
  const select = (sid: number) => {
    try {
      sessionStorage.setItem(STORE, String(sid))
    } catch {
      /* приватный режим: выбор живёт только в адресе */
    }
    setParams(
      prev => {
        const next = new URLSearchParams(prev)
        next.set('child', String(sid))
        next.delete('page')
        return next
      },
      { replace: true },
    )
  }
  return { ...picked, select }
}

export const ChildContext = createContext<Child | null>(null)

/** Ребёнок, выбранный в ChildGate. Вне ChildGate — ошибка разработки. */
export function useCurrentChild(): Child {
  const child = useContext(ChildContext)
  if (!child) throw new Error('useCurrentChild вне ChildGate')
  return child
}
