/* Панель подробностей записи справа (Sheet): таблица показывает главное, клик по строке открывает всё остальное здесь.
   Состав: надзаголовок, заголовок, метка статуса, разделы «подпись — значение», действия внизу.
   <DetailSheet open title="REQ-2" onClose={…} footer={<Button>…</Button>}><DetailSection><DetailRow label="Телефон">…</DetailRow></DetailSection></DetailSheet> */
import type { ReactNode } from 'react'
import { Sheet, SheetContent, SheetDescription, SheetFooter, SheetHeader, SheetTitle } from '@/components/ui/sheet'
import { cn } from '@/lib/utils'

type Props = {
  open: boolean
  onClose: () => void
  /** Мелкая подпись над заголовком: тип записи («Заявка на подключение»). */
  eyebrow?: string
  title: string
  /** Строка под заголовком (дата, номер). */
  subtitle?: string
  /** Метка статуса рядом с заголовком. */
  badge?: ReactNode
  children: ReactNode
  /** Действия внизу панели. */
  footer?: ReactNode
}

export function DetailSheet({ open, onClose, eyebrow, title, subtitle, badge, children, footer }: Props) {
  return (
    <Sheet open={open} onOpenChange={o => !o && onClose()}>
      <SheetContent className="gap-0 data-[side=right]:w-full data-[side=right]:sm:max-w-md">
        <SheetHeader className="border-b border-slate-100 px-6 py-5">
          {eyebrow && <span className="text-[10px] font-bold tracking-wider text-brand uppercase">{eyebrow}</span>}
          <div className="flex flex-wrap items-center gap-2 pr-8">
            <SheetTitle className="text-base font-extrabold text-heading">{title}</SheetTitle>
            {badge}
          </div>
          <SheetDescription className={cn('text-xs text-slate-500', !subtitle && 'sr-only')}>{subtitle ?? title}</SheetDescription>
        </SheetHeader>
        <div className="flex flex-1 flex-col gap-5 overflow-y-auto px-6 py-5">{children}</div>
        {footer && <SheetFooter className="flex-row flex-wrap justify-end gap-2 border-t border-slate-100 px-6 py-4 *:max-sm:flex-1">{footer}</SheetFooter>}
      </SheetContent>
    </Sheet>
  )
}

/** Раздел панели: необязательный заголовок и строки. */
export function DetailSection({ title, children }: { title?: string; children: ReactNode }) {
  return (
    <section>
      {title && <h3 className="mb-2 text-[11px] font-semibold tracking-wide text-slate-400 uppercase">{title}</h3>}
      <dl className="divide-y divide-slate-100 rounded-xl border border-slate-200/80">{children}</dl>
    </section>
  )
}

/** Строка «подпись — значение». Длинное значение переносится под подпись. */
export function DetailRow({ label, children, block }: { label: string; children: ReactNode; block?: boolean }) {
  return (
    <div className={cn('px-4 py-2.5 text-xs', block ? 'flex flex-col gap-1' : 'flex items-start justify-between gap-4')}>
      <dt className="shrink-0 text-slate-500">{label}</dt>
      <dd className={cn('min-w-0 font-medium break-words text-heading', !block && 'text-right')}>{children}</dd>
    </div>
  )
}
