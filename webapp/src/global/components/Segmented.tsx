/* Переключатель разделов экрана (вкладки): «Расписание / Материалы», «Начисления / Квитанции / История баллов».
   На телефоне растягивается на всю ширину, вкладки делят её поровну. */
import { cn } from '@/lib/utils'

type Option<V extends string> = { value: V; label: string }

export function Segmented<V extends string>({ label, value, options, onChange }: { label: string; value: V; options: Option<V>[]; onChange: (v: V) => void }) {
  return (
    <div role="tablist" aria-label={label} className="flex w-full gap-1 rounded-xl border border-slate-200 bg-slate-100/70 p-1 sm:w-fit">
      {options.map(o => {
        const active = o.value === value
        return (
          <button
            key={o.value}
            type="button"
            role="tab"
            aria-selected={active}
            onClick={() => onChange(o.value)}
            className={cn(
              'min-h-9 flex-1 rounded-lg px-4 text-xs font-semibold whitespace-nowrap transition sm:flex-none',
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
