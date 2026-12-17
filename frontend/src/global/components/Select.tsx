/* Выпадающий список на Radix Select (shadcn) вместо системного <select>: одинаков во всех браузерах и в тон интерфейсу.
   Варианты задаются как у <select> — дочерними <option value>…</option>, поэтому замена системного списка не меняет разметку вариантов.
   Пустое значение '' («Все», «Выберите…») у Radix запрещено — внутри подменяется служебным ключом. */
import { Children, isValidElement, type ReactElement, type ReactNode, type Ref } from 'react'
import { useController, type Control, type FieldValues, type Path } from 'react-hook-form'
import { Select as Root, SelectContent, SelectItem, SelectTrigger, SelectValue } from '@/components/ui/select'
import { cn } from '@/lib/utils'

const EMPTY = '__empty__'

type OptionProps = { value?: string | number; children?: ReactNode; disabled?: boolean }

function readOptions(children: ReactNode) {
  return Children.toArray(children)
    .filter((c): c is ReactElement<OptionProps> => isValidElement(c) && c.type === 'option')
    .map(o => ({ value: String(o.props.value ?? ''), label: o.props.children, disabled: o.props.disabled }))
}

export type SelectProps = {
  value: string
  onChange: (value: string) => void
  /** Варианты: <option value="…">подпись</option>. */
  children: ReactNode
  id?: string
  disabled?: boolean
  /** Текст при пустом значении, если среди вариантов нет пункта с value="". */
  placeholder?: string
  /** md — поле формы диалога (как inputClass), sm — панель фильтров и шапка. */
  size?: 'sm' | 'md'
  className?: string
  onBlur?: () => void
  ref?: Ref<HTMLButtonElement>
  'aria-label'?: string
  'aria-invalid'?: boolean
  'aria-describedby'?: string
}

export function Select({ value, onChange, children, placeholder, size = 'md', className, disabled, onBlur, ...trigger }: SelectProps) {
  const options = readOptions(children)
  const key = (v: string) => (v === '' ? EMPTY : v)
  const hasEmpty = options.some(o => o.value === '')
  // '' без пункта «Все/Выберите» — показываем placeholder (Radix показывает его при значении '')
  const current = value === '' && !hasEmpty ? '' : key(value)
  return (
    <Root
      value={current}
      disabled={disabled}
      onValueChange={v => onChange(v === EMPTY ? '' : v)}
      onOpenChange={open => !open && onBlur?.()}
    >
      <SelectTrigger
        {...trigger}
        className={cn(
          'w-full min-w-0 cursor-pointer rounded-xl border border-slate-200 bg-white text-left text-xs text-slate-700 transition-colors hover:border-slate-300',
          'focus-visible:border-brand data-[state=open]:border-brand aria-invalid:border-rose-400',
          size === 'md' ? 'h-[38px] px-3' : 'h-[34px] px-3 font-medium',
          className,
        )}
      >
        <SelectValue placeholder={placeholder} />
      </SelectTrigger>
      <SelectContent className="max-h-72 rounded-xl border-slate-200 text-xs shadow-lg">
        {options.map(o => (
          <SelectItem key={o.value} value={key(o.value)} disabled={o.disabled} className="cursor-pointer rounded-lg py-2 text-slate-700 data-[state=checked]:font-semibold">
            {o.label}
          </SelectItem>
        ))}
      </SelectContent>
    </Root>
  )
}

/** Select, привязанный к полю react-hook-form. `onValueChange` — дополнительная реакция на выбор (например, снять ошибку сервера). */
export function FormSelect<T extends FieldValues>({
  control,
  name,
  onValueChange,
  ...rest
}: Omit<SelectProps, 'value' | 'onChange' | 'onBlur' | 'ref'> & { control: Control<T>; name: Path<T>; onValueChange?: (value: string) => void }) {
  // ref поля — колбэк react-hook-form (фокус на поле с ошибкой), а не объект useRef
  const {
    field: { ref: focusRef, value, onBlur, onChange },
  } = useController({ control, name })
  return (
    <Select
      {...rest}
      ref={focusRef}
      value={value == null ? '' : String(value)}
      onBlur={onBlur}
      onChange={v => {
        onChange(v)
        onValueChange?.(v)
      }}
    />
  )
}
