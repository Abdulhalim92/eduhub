import { ChevronRight } from 'lucide-react'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { cn } from '@/lib/utils'

/** Плитка показателя: подпись, крупное значение, пояснение (прототип: ui.js tile).
    to — плитка-ссылка: клик открывает список, отфильтрованный по этому показателю (например, «Баланс в минусе» → реестр с фильтром). */
export function StatTile({
  label,
  value,
  sub,
  valueClassName,
  subClassName,
  to,
}: {
  label: string
  value: string
  sub: string
  valueClassName?: string
  subClassName?: string
  to?: string
}) {
  const body = (
    <>
      <div className="flex items-center justify-between gap-2 text-xs font-medium text-slate-500">
        {label}
        {to && <ChevronRight className="size-4 shrink-0 text-slate-300 transition group-hover:translate-x-0.5 group-hover:text-brand" aria-hidden />}
      </div>
      <div className={cn('mt-2 text-lg leading-tight font-extrabold text-heading tabular-nums sm:text-2xl xl:text-3xl', valueClassName)}>{value}</div>
      <div className={cn('mt-2 text-[11px] text-slate-500 sm:text-xs', subClassName)}>{sub}</div>
    </>
  )
  if (!to) return <Panel className="p-4 sm:p-5">{body}</Panel>
  return (
    <Panel className="group transition hover:border-brand/40 hover:shadow-sm">
      <Link to={to} className="block rounded-2xl p-4 focus-visible:ring-2 focus-visible:ring-brand/30 focus-visible:outline-none sm:p-5">
        {body}
      </Link>
    </Panel>
  )
}
