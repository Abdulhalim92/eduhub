/* Аватар собеседника: фото (только у взрослых, BR-050) или инициалы. */
import { useState } from 'react'
import { cn } from '@/lib/utils'

const initials = (name: string) =>
  name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map(p => p[0]?.toUpperCase())
    .join('')

export function Avatar({ name, url, className }: { name: string; url: string | null; className?: string }) {
  const [broken, setBroken] = useState(false)
  return (
    <span className={cn('flex size-10 shrink-0 items-center justify-center overflow-hidden rounded-full bg-brand-light text-xs font-bold text-brand', className)} aria-hidden>
      {url && !broken ? <img src={url} alt="" className="size-full object-cover" onError={() => setBroken(true)} /> : initials(name)}
    </span>
  )
}
