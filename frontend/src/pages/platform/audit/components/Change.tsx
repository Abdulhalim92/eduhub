/* «Было → Стало»: только изменившиеся поля; вложенные объекты разворачиваются в «limits.staff». */
import { useTranslation } from 'react-i18next'
import type { AuditEntry } from '../api/types'
import { fieldLabel } from './labels'

type Flat = Record<string, unknown>

function flatten(obj: Record<string, unknown> | null, prefix = '', out: Flat = {}): Flat {
  for (const [k, v] of Object.entries(obj ?? {})) {
    if (v && typeof v === 'object' && !Array.isArray(v)) flatten(v as Record<string, unknown>, `${prefix}${k}.`, out)
    else out[prefix + k] = v
  }
  return out
}

export function Change({ e }: { e: AuditEntry }) {
  const { t } = useTranslation()
  const value = (v: unknown) => (v === true ? t('audit.yes') : v === false ? t('audit.no') : v === null || v === undefined ? '—' : Array.isArray(v) ? v.join(', ') : String(v))
  const b = flatten(e.before)
  const a = flatten(e.after)
  const keys = [...new Set([...Object.keys(b), ...Object.keys(a)])].filter(k => JSON.stringify(b[k]) !== JSON.stringify(a[k]))
  if (!keys.length) return <span className="text-slate-300">—</span>
  return (
    <ul className="flex flex-col gap-0.5 text-[11px] leading-relaxed">
      {keys.map(k => (
        <li key={k}>
          <span className="text-slate-400">{fieldLabel(t, k)}:</span>{' '}
          {k in b && (
            <>
              <span className="text-slate-400 line-through">{value(b[k])}</span> →{' '}
            </>
          )}
          <strong className="text-heading">{k in a ? value(a[k]) : '—'}</strong>
        </li>
      ))}
    </ul>
  )
}
