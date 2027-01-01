/* Переключатель разделов экрана (вкладки): «Расписание / Материалы», «Начисления / Квитанции / История баллов».
   На телефоне растягивается на всю ширину, вкладки делят её поровну; если вкладки не помещаются, полоса прокручивается
   и выбранная вкладка прокручивается в видимую часть. */
import { useEffect, useRef } from 'react'
import { cn } from '@/lib/utils'

type Option<V extends string> = { value: V; label: string }

export function Segmented<V extends string>({ label, value, options, onChange }: { label: string; value: V; options: Option<V>[]; onChange: (v: V) => void }) {
  const activeRef = useRef<HTMLButtonElement>(null)
  useEffect(() => {
    // прокручиваем только полосу вкладок, не страницу
    const el = activeRef.current
    const box = el?.parentElement
    if (!el || !box) return
    if (el.offsetLeft < box.scrollLeft) box.scrollLeft = el.offsetLeft - 4
    else if (el.offsetLeft + el.offsetWidth > box.scrollLeft + box.clientWidth) box.scrollLeft = el.offsetLeft + el.offsetWidth - box.clientWidth + 4
  }, [value])
  return (
    <div role="tablist" aria-label={label} className="relative flex w-full gap-1 overflow-x-auto [scrollbar-width:none] rounded-xl border border-slate-200 bg-slate-100/70 p-1 sm:w-fit">
      {options.map(o => {
        const active = o.value === value
        return (
          <button
            key={o.value}
            ref={active ? activeRef : undefined}
            type="button"
            role="tab"
            aria-selected={active}
            onClick={() => onChange(o.value)}
            className={cn(
              'min-h-9 flex-1 shrink-0 rounded-lg px-3 text-xs sm:px-4 font-semibold whitespace-nowrap transition sm:flex-none',
              active ? 'bg-white text-heading shadow-xs' : 'text-slate-500 hover:text-slate-700',
            )}
          >
            {o.label}
          </button>
        )
      })}
    </div>
  )
}
