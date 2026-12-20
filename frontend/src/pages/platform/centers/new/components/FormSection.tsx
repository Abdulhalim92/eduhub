/* Раздел формы подключения: иконка, заголовок, пояснение и поля. Разделы отделены линией. */
import type { LucideIcon } from 'lucide-react'
import type { ReactNode } from 'react'

export function FormSection({ icon: Icon, title, hint, children }: { icon: LucideIcon; title: string; hint: string; children: ReactNode }) {
  return (
    <section className="flex flex-col gap-4 border-slate-100 not-first:border-t not-first:pt-6">
      <div className="flex items-start gap-3">
        <span className="grid size-9 shrink-0 place-items-center rounded-lg bg-brand-subtle text-brand" aria-hidden>
          <Icon className="size-4" />
        </span>
        <div>
          <h2 className="text-sm font-bold text-heading">{title}</h2>
          <p className="text-[11px] text-slate-500">{hint}</p>
        </div>
      </div>
      {children}
    </section>
  )
}
