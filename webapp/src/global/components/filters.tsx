/* Элементы панели фильтров реестров: поиск с задержкой, выпадающий список, чип быстрого фильтра. */
import { Search } from 'lucide-react'
import { useEffect, useRef, useState, type ReactNode } from 'react'
import { useDebounce } from '@/global/hooks/use-debounce'
import { filterLabelClass } from './form-styles'
import { Select } from './Select'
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

export function FilterSelect({
  label,
  value,
  onChange,
  children,
}: {
  label: string
  value: string
  onChange: (v: string) => void
  children: ReactNode
}) {
  return (
    // на телефоне подпись над списком и список во всю ширину — поля фильтров не «пляшут» по ширине
    <label className={filterLabelClass}>
      <span className="shrink-0">{label}</span>
      <Select size="sm" value={value} onChange={onChange} className="sm:w-auto sm:min-w-40 sm:max-w-64">
        {children}
      </Select>
    </label>
  )
}

export function FilterChip({ active, onClick, children }: { active: boolean; onClick: () => void; children: ReactNode }) {
  return (
    <button
      type="button"
      aria-pressed={active}
      onClick={onClick}
      className={cn(
        'rounded-xl border px-3 py-1.5 text-xs font-semibold transition',
        active ? 'border-brand bg-brand text-white' : 'border-slate-200 bg-white text-slate-600 hover:bg-slate-50',
      )}
    >
      {children}
    </button>
  )
}
