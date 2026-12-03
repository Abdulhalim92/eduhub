/* Карточка курса в разделе: обложка, название (ссылка или текст), подпись и место под действие. */
import type { ReactNode } from 'react'
import { Link } from 'react-router'
import { assetUrl } from '@/lib/assets'

export function CourseTile({ title, cover, to, sub, children }: { title: string; cover: string; to?: string; sub: ReactNode; children?: ReactNode }) {
  return (
    <li className="flex flex-col overflow-hidden rounded-2xl border border-slate-200 bg-card" aria-label={title}>
      <div className="aspect-[16/7] bg-brand-light">{cover && <img src={assetUrl(cover)} alt="" loading="lazy" className="h-full w-full object-cover" />}</div>
      <div className="flex flex-1 flex-col gap-2 p-4 text-xs">
        {to ? (
          <Link to={to} className="font-semibold text-heading hover:text-brand">
            {title}
          </Link>
        ) : (
          <span className="font-semibold text-heading">{title}</span>
        )}
        <div className="flex-1 text-[11px] text-slate-500">{sub}</div>
        {children}
      </div>
    </li>
  )
}

export function TileGrid({ children }: { children: ReactNode }) {
  return <ul className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-3">{children}</ul>
}
