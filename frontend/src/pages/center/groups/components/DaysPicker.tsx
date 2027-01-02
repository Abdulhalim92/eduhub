/* Дни занятий группы (CTR-GRP-010): любой набор дней недели от одного до семи. Семь переключателей Пн…Вс и готовые наборы
   сервера («Пн, Ср, Пт», «Пн–Пт») для быстрого выбора. Значение формы — дни через запятую («1,3»), 0 — понедельник. */
import { useController, type Control } from 'react-hook-form'
import { useTranslation } from 'react-i18next'
import { FilterChip } from '@/global/components/filters'

type Props = { control: Control<Record<string, string>>; name: string; days: string[]; presets: string[]; onChange: () => void; describedBy?: string; invalid?: boolean }

const toList = (csv: string) => (csv ? csv.split(',').map(Number) : [])
const toCsv = (list: number[]) => [...new Set(list)].sort((a, b) => a - b).join(',')

/** Подпись набора («Пн–Пт», «Вт, Чт, Сб») → дни; неизвестная подпись — []. */
function presetDays(label: string, days: string[]): number[] {
  const out: number[] = []
  for (const part of label.split(',').map(s => s.trim())) {
    const range = part.split(/[–-]/)
    if (range.length === 2) {
      const [a, b] = range.map(x => days.indexOf(x))
      if (a < 0 || b < a) return []
      for (let i = a; i <= b; i++) out.push(i)
      continue
    }
    const i = days.indexOf(part)
    if (i < 0) return []
    out.push(i)
  }
  return out
}

export function DaysPicker({ control, name, days, presets, onChange, describedBy, invalid }: Props) {
  const { t } = useTranslation()
  const { field } = useController({ control, name })
  const selected = toList(field.value)
  const value = toCsv(selected)
  const set = (list: number[]) => {
    field.onChange(toCsv(list))
    onChange()
  }

  return (
    <div className="flex flex-col gap-2">
      <div role="group" id={`grp-${name}`} aria-label={t('groups.form.schedule')} aria-describedby={describedBy} aria-invalid={invalid || undefined} className="flex flex-wrap gap-1.5">
        {days.map((label, i) => (
          <FilterChip key={label} active={selected.includes(i)} onClick={() => set(selected.includes(i) ? selected.filter(d => d !== i) : [...selected, i])}>
            {label}
          </FilterChip>
        ))}
      </div>
      {presets.length > 0 && (
        <div className="flex flex-wrap items-center gap-1.5">
          <span className="text-[11px] text-slate-500">{t('groups.form.presets')}</span>
          {presets.map(p => {
            const list = presetDays(p, days)
            if (list.length === 0) return null
            return (
              <button
                key={p}
                type="button"
                onClick={() => set(list)}
                aria-pressed={toCsv(list) === value}
                className="rounded-lg px-2 py-1 text-[11px] font-semibold text-brand hover:bg-brand-subtle aria-pressed:bg-brand-subtle"
              >
                {p}
              </button>
            )
          })}
        </div>
      )}
    </div>
  )
}
