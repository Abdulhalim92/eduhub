import type { ReactNode } from 'react'

/** Заголовок экрана с подзаголовком и главной кнопкой справа (docs/design/ui-principles.md → «Компоновка»). */
export function PageHeader({ title, subtitle, actions }: { title: string; subtitle?: string; actions?: ReactNode }) {
  return (
    <div className="flex flex-wrap items-center justify-between gap-4">
      <div>
        <h1 className="text-xl font-extrabold tracking-tight text-heading sm:text-2xl">{title}</h1>
        {subtitle && <p className="mt-1 text-xs text-slate-500">{subtitle}</p>}
      </div>
      {/* на телефоне кнопки растягиваются на всю ширину (в том числе внутри обёртки; по две в ряд, если помещаются) — не висят «лесенкой» слева */}
      {actions && <div className="flex w-full flex-wrap items-center gap-2 sm:w-auto sm:gap-3 max-sm:*:grow max-sm:[&_[data-slot=button]]:grow">{actions}</div>}
    </div>
  )
}
