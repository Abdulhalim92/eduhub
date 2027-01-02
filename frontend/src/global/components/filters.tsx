/* Элементы панели фильтров реестров: поиск с задержкой, выпадающий список, чип и полоса быстрых фильтров, фильтр-кнопка с иконкой. */
import { ChevronDown, Search, type LucideIcon } from 'lucide-react'
import { Children, isValidElement, useEffect, useRef, useState, type ReactNode } from 'react'
import { DropdownMenu, DropdownMenuContent, DropdownMenuLabel, DropdownMenuRadioGroup, DropdownMenuRadioItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu'
import { useDebounce } from '@/global/hooks/use-debounce'
import { cn } from '@/lib/utils'

/** Поиск: значение уходит наружу через `delay` мс после последнего ввода (useDebounce) — не дёргаем api на каждую букву. */
export function SearchInput({
  value,
  onChange,
  placeholder,
  label,
  delay = 250,
}: {
  value: string
  onChange: (v: string) => void
  placeholder: string
  label: string
  delay?: number
}) {
  const [text, setText] = useState(value)
  const [seen, setSeen] = useState(value)
  // значение сменили снаружи (сброс фильтров, переход «назад») — показать его в поле
  if (value !== seen) {
    setSeen(value)
    setText(value)
  }
  const debounced = useDebounce(text, delay)
  // последние value и onChange — без них в зависимостях эффекта: иначе он срабатывал бы на каждый рендер
  const latest = useRef({ value, onChange })
  useEffect(() => {
    latest.current = { value, onChange }
  })
  useEffect(() => {
    const v = debounced.trim()
    if (v !== latest.current.value) latest.current.onChange(v)
  }, [debounced])

  return (
    <div className="relative w-full sm:w-80">
      <Search className="absolute top-1/2 left-3 size-4 -translate-y-1/2 text-slate-400" aria-hidden />
      <input
        type="search"
        value={text}
        aria-label={label}
        placeholder={placeholder}
        onChange={e => setText(e.target.value)}
        className="w-full rounded-xl border border-slate-200 bg-slate-50 py-2 pr-3 pl-9 text-xs focus:border-brand focus:bg-white focus:outline-none"
      />
    </div>
  )
}

/** Текст подписи пункта <option>: строка, число или их массив. */
function optionText(node: ReactNode): string {
  if (node === null || node === undefined || typeof node === 'boolean') return ''
  if (typeof node === 'string' || typeof node === 'number') return String(node)
  if (Array.isArray(node)) return node.map(optionText).join('')
  if (isValidElement<{ children?: ReactNode }>(node)) return optionText(node.props.children)
  return ''
}

/** Пункты списка из дочерних <option value>…</option> (так страницы и описывают фильтр). */
function readOptions(children: ReactNode): { value: string; label: string }[] {
  return Children.toArray(children).flatMap(ch =>
    isValidElement<{ value?: string | number; children?: ReactNode }>(ch) && ch.type === 'option'
      ? [{ value: String(ch.props.value ?? ''), label: optionText(ch.props.children) }]
      : [],
  )
}

/** Фильтр-кнопка «Подпись: значение ▾» со списком. Пункты — дочерние <option>; первый пункт — «все» (значение по умолчанию).
    Выбрано не «все» — кнопка подсвечена. */
export function FilterSelect({
  label,
  value,
  onChange,
  children,
  icon: Icon,
}: {
  label: string
  value: string
  onChange: (v: string) => void
  children: ReactNode
  icon?: LucideIcon
}) {
  const options = readOptions(children)
  const current = options.find(o => o.value === value)
  const active = options.length > 0 && value !== options[0].value
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <button
          type="button"
          aria-label={`${label}: ${current?.label ?? value}`}
          className={cn(
            'inline-flex h-9 max-w-full min-w-0 items-center gap-1.5 rounded-xl border px-3 text-xs transition focus-visible:ring-2 focus-visible:ring-brand/30 focus-visible:outline-none max-sm:w-full',
            active ? 'border-brand/40 bg-brand-subtle text-brand' : 'border-slate-200 bg-white text-slate-500 hover:bg-slate-50',
          )}
        >
          {Icon && <Icon className="size-3.5 shrink-0" aria-hidden />}
          <span className="shrink-0">{label}:</span>
          <span className={cn('truncate font-semibold', active ? 'text-brand' : 'text-heading')}>{current?.label ?? value}</span>
          <ChevronDown className="ml-auto size-3.5 shrink-0 opacity-60" aria-hidden />
        </button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="start" className="w-auto max-w-72 min-w-48 rounded-xl p-1.5">
        <DropdownMenuRadioGroup value={value} onValueChange={onChange}>
          {options.map(o => (
            <DropdownMenuRadioItem key={o.value} value={o.value} className="rounded-lg py-1.5 text-xs data-[state=checked]:bg-brand-subtle data-[state=checked]:font-semibold">
              {o.label}
            </DropdownMenuRadioItem>
          ))}
        </DropdownMenuRadioGroup>
      </DropdownMenuContent>
    </DropdownMenu>
  )
}

export function FilterChip({ active, onClick, children }: { active: boolean; onClick: () => void; children: ReactNode }) {
  return (
    <button
      type="button"
      aria-pressed={active}
      onClick={onClick}
      className={cn(
        'h-9 rounded-xl border px-3 text-xs font-semibold whitespace-nowrap transition',
        // выбранный — сплошной цвет бренда: отличается от невыбранного с первого взгляда
        active ? 'border-brand bg-brand text-white hover:bg-brand-dark' : 'border-slate-200 bg-white text-slate-600 hover:bg-slate-50 hover:text-heading',
      )}
    >
      {children}
    </button>
  )
}

/** Быстрые фильтры одной полосой-переключателем: подпись и, если есть, счётчик. На узком экране полоса прокручивается. */
export function SegmentedFilter<V extends string>({
  label,
  value,
  options,
  onChange,
}: {
  label: string
  value: V
  options: { value: V; label: string; count?: number | null }[]
  onChange: (v: V) => void
}) {
  return (
    <div role="group" aria-label={label} className="-mx-1 max-w-full overflow-x-auto px-1">
      <div className="flex w-max items-center gap-0.5 rounded-xl bg-slate-100 p-1">
        {options.map(o => {
          const active = o.value === value
          return (
            <button
              key={o.value}
              type="button"
              aria-pressed={active}
              onClick={() => onChange(o.value)}
              className={cn(
                'rounded-lg px-3 py-1.5 text-xs font-semibold whitespace-nowrap transition',
                active ? 'bg-white text-heading shadow-xs' : 'text-slate-500 hover:text-heading',
              )}
            >
              {o.label}
              {o.count != null && <span className="ml-1.5 font-medium text-slate-400 tabular-nums">{o.count}</span>}
            </button>
          )
        })}
      </div>
    </div>
  )
}

/** Фильтр-кнопка с иконкой и списком значений. Выбрано значение — кнопка подсвечена и с точкой, подсказка называет значение. */
export function IconFilter({
  icon: Icon,
  label,
  allLabel,
  value,
  allValue = 'all',
  options,
  onChange,
}: {
  icon: LucideIcon
  label: string
  allLabel: string
  value: string
  allValue?: string
  options: { value: string; label: string }[]
  onChange: (v: string) => void
}) {
  const active = value !== allValue
  const current = options.find(o => o.value === value)?.label ?? value
  const title = active ? `${label}: ${current}` : label
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <button
          type="button"
          title={title}
          aria-label={title}
          className={cn(
            'relative grid size-9 shrink-0 place-items-center rounded-xl border transition focus-visible:ring-2 focus-visible:ring-brand/30 focus-visible:outline-none',
            active ? 'border-brand/40 bg-brand-subtle text-brand' : 'border-slate-200 bg-white text-slate-500 hover:bg-slate-50 hover:text-heading',
          )}
        >
          <Icon className="size-4" aria-hidden />
          {active && <span className="absolute top-1.5 right-1.5 size-1.5 rounded-full bg-brand ring-2 ring-brand-subtle" aria-hidden />}
        </button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end" className="w-56 rounded-xl p-1.5">
        <DropdownMenuLabel className="text-[11px]">{label}</DropdownMenuLabel>
        <DropdownMenuRadioGroup value={value} onValueChange={onChange}>
          {[{ value: allValue, label: allLabel }, ...options].map(o => (
            <DropdownMenuRadioItem key={o.value} value={o.value} className="rounded-lg py-1.5 text-xs data-[state=checked]:bg-brand-subtle data-[state=checked]:font-semibold">
              {o.label}
            </DropdownMenuRadioItem>
          ))}
        </DropdownMenuRadioGroup>
      </DropdownMenuContent>
    </DropdownMenu>
  )
}
