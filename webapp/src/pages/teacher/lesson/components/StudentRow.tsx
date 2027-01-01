/* Ученик в журнале (LRN-TCH-020): статус, минуты опоздания, оценка по шкале центра (BR-057), теги поведения.
   Вне окна отметок — только показ. Оценка, поставленная по другой шкале, показывается в своей («4 из 5»). */
import { ChevronDown } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import type { TFunction } from 'i18next'
import { inputClass } from '@/global/components/form-styles'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { cn } from '@/lib/utils'
import type { AttendanceEntry, AttendanceRow, AttendanceStatus } from '../../api/types'
import { parseTags, TAGS, toggleTag } from '../../lib/journal'

const STATUSES: AttendanceStatus[] = ['present', 'late', 'absent', 'excused']
const TONE: Record<AttendanceStatus, BadgeTone> = { present: 'emerald', late: 'amber', absent: 'rose', excused: 'slate' }
const ACTIVE: Record<AttendanceStatus, string> = {
  present: 'border-emerald-300 bg-emerald-100 text-emerald-800',
  late: 'border-amber-300 bg-amber-100 text-amber-800',
  absent: 'border-rose-300 bg-rose-100 text-rose-700',
  excused: 'border-slate-300 bg-slate-200 text-slate-700',
}

type Props = {
  row: AttendanceRow
  entry: AttendanceEntry
  scale: number
  editable: boolean
  dirty: boolean
  onChange: (e: AttendanceEntry) => void
}

export function StudentRow({ row, entry, scale, editable, dirty, onChange }: Props) {
  const { t } = useTranslation()
  const [open, setOpen] = useState(false)
  const tags = parseTags(entry.tags)
  const tagLabel = (value: string) => {
    const known = TAGS.find(x => x.value === value)
    return known ? t(`teacher.tags.${known.key}`) : value
  }
  // Оценка, поставленная не по текущей шкале (другая шкала или до введения шкал), показывается подписью; новая — по текущей шкале.
  const legacy = entry.grade !== null && entry.grade === row.grade && row.gradeScale !== scale ? gradeText(t, row.grade, row.gradeScale) : null

  if (!editable)
    return (
      <li className="px-4 py-3 sm:px-5">
        <div className="flex items-center justify-between gap-3">
          <span className="min-w-0 truncate text-sm font-semibold text-heading">{row.name}</span>
          <StatusBadge tone={TONE[row.status]}>
            {row.status === 'late' && row.lateMin > 0 ? `${t('teacher.lesson.status.late')} · ${row.lateMin}′` : t(`teacher.lesson.status.${row.status}`)}
          </StatusBadge>
        </div>
        {(row.grade !== null || tags.length > 0) && (
          <div className="mt-1.5 flex flex-wrap items-center gap-1.5 text-[11px] text-slate-600">
            {row.grade !== null && (
              <span className="font-semibold">
                {t('teacher.lesson.grade')}: {gradeText(t, row.grade, row.gradeScale)}
              </span>
            )}
            {tags.map(tag => (
              <span key={tag} className="rounded-full bg-slate-100 px-2 py-0.5">
                {tagLabel(tag)}
              </span>
            ))}
          </div>
        )}
      </li>
    )

  const set = (patch: Partial<AttendanceEntry>) => onChange({ ...entry, ...patch })
  const id = `st-${row.studentId}`
  return (
    <li className={cn('px-4 py-3 sm:px-5', dirty && 'bg-amber-50/50')}>
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center sm:justify-between">
        <span className="min-w-0 truncate text-sm font-semibold text-heading">
          {row.name}
          {dirty && <span className="ml-1.5 inline-block size-1.5 rounded-full bg-amber-500 align-middle" aria-hidden />}
        </span>
        <div role="radiogroup" aria-label={row.name} className="grid grid-cols-4 gap-1 sm:flex">
          {STATUSES.map(s => (
            <button
              key={s}
              type="button"
              role="radio"
              aria-checked={entry.status === s}
              aria-label={t(`teacher.lesson.status.${s}`)}
              onClick={() => set({ status: s, lateMin: s === 'late' ? entry.lateMin || 5 : entry.lateMin })}
              className={cn(
                'min-h-9 rounded-lg border px-2 text-[11px] font-semibold transition',
                entry.status === s ? ACTIVE[s] : 'border-slate-200 bg-white text-slate-500 hover:bg-slate-50',
              )}
            >
              <span className="sm:hidden">{t(`teacher.lesson.statusShort.${s}`)}</span>
              <span className="max-sm:hidden">{t(`teacher.lesson.status.${s}`)}</span>
            </button>
          ))}
        </div>
      </div>

      <div className="mt-2 flex flex-wrap items-end gap-3">
        {entry.status === 'late' && (
          <label className="flex flex-col gap-1 text-[11px] font-semibold text-slate-600" htmlFor={`${id}-late`}>
            {t('teacher.lesson.lateMin')}
            <input
              id={`${id}-late`}
              aria-invalid={entry.lateMin >= 1 ? undefined : true}
              type="number"
              inputMode="numeric"
              min={1}
              max={600}
              value={entry.lateMin || ''}
              onChange={e => set({ lateMin: Math.max(0, Math.floor(Number(e.target.value) || 0)) })}
              className={cn(inputClass(!(entry.lateMin >= 1)), 'w-24')}
            />
          </label>
        )}
        <GradeInput id={`${id}-grade`} grade={entry.grade} scale={scale} legacy={legacy} onChange={grade => set({ grade })} />
        <button
          type="button"
          aria-expanded={open}
          onClick={() => setOpen(o => !o)}
          className="flex min-h-9 items-center gap-1 rounded-lg px-2 text-[11px] font-semibold text-brand hover:bg-brand-subtle"
        >
          {t('teacher.lesson.tags')}
          {tags.length > 0 && ` · ${tags.length}`}
          <ChevronDown className={cn('size-3.5 transition', open && 'rotate-180')} aria-hidden />
        </button>
      </div>

      {open && (
        <div className="mt-2 flex flex-wrap gap-1.5">
          {TAGS.map(tag => {
            const on = tags.includes(tag.value)
            return (
              <button
                key={tag.value}
                type="button"
                aria-pressed={on}
                onClick={() => set({ tags: toggleTag(entry.tags, tag.value) })}
                className={cn(
                  'min-h-8 rounded-full border px-3 text-[11px] font-medium transition',
                  on ? (tag.warning ? 'border-rose-300 bg-rose-100 text-rose-700' : 'border-emerald-300 bg-emerald-100 text-emerald-800') : 'border-slate-200 bg-white text-slate-600 hover:bg-slate-50',
                )}
              >
                {t(`teacher.tags.${tag.key}`)}
              </button>
            )
          })}
        </div>
      )}
      {!open && tags.length > 0 && (
        <div className="mt-1.5 flex flex-wrap gap-1.5 text-[11px] text-slate-600">
          {tags.map(tag => (
            <span key={tag} className="rounded-full bg-slate-100 px-2 py-0.5">
              {tagLabel(tag)}
            </span>
          ))}
        </div>
      )}
    </li>
  )
}

/** «4 из 5»; без шкалы (оценка поставлена до введения шкал) — просто число. */
const gradeText = (t: TFunction, grade: number | null, scale: number | null) =>
  grade === null ? '' : scale === null ? String(grade) : t('teacher.lesson.gradeOf', { grade, scale })

/** Оценка: шкала 5 — кнопки 1–5 и «Без оценки»; шкала 100 — число от 0 до 100. */
function GradeInput({ id, grade, scale, legacy, onChange }: { id: string; grade: number | null; scale: number; legacy: string | null; onChange: (g: number | null) => void }) {
  const { t } = useTranslation()
  const [text, setText] = useState(grade === null ? '' : String(grade))
  if (scale <= 10)
    return (
      <div className="flex flex-col gap-1">
        <span className="text-[11px] font-semibold text-slate-600">
          {t('teacher.lesson.grade')}
          {legacy !== null && <span className="font-normal text-slate-400"> · {legacy}</span>}
        </span>
        <div role="radiogroup" aria-label={t('teacher.lesson.grade')} className="flex gap-1">
          {Array.from({ length: scale }, (_, i) => i + 1).map(n => (
            <button
              key={n}
              type="button"
              role="radio"
              aria-checked={grade === n && legacy === null}
              onClick={() => onChange(grade === n && legacy === null ? null : n)}
              className={cn(
                'size-9 rounded-lg border text-xs font-bold tabular-nums transition',
                grade === n && legacy === null ? 'border-brand bg-brand text-white' : 'border-slate-200 bg-white text-slate-600 hover:bg-slate-50',
              )}
            >
              {n}
            </button>
          ))}
          {grade !== null && (
            <button type="button" onClick={() => onChange(null)} className="min-h-9 rounded-lg px-2 text-[11px] font-semibold text-slate-500 hover:bg-slate-100">
              {t('teacher.lesson.gradeClear')}
            </button>
          )}
        </div>
      </div>
    )
  const invalid = text !== '' && !(/^\d{1,3}$/.test(text) && Number(text) <= scale)
  return (
    <label className="flex flex-col gap-1 text-[11px] font-semibold text-slate-600" htmlFor={id}>
      <span>
        {t('teacher.lesson.grade')}
        {legacy !== null && <span className="font-normal text-slate-400"> · {legacy}</span>}
      </span>
      <input
        id={id}
        aria-invalid={invalid || undefined}
        type="text"
        inputMode="numeric"
        placeholder={t('teacher.lesson.gradeRange', { scale })}
        value={text}
        onChange={e => {
          const v = e.target.value.trim()
          setText(v)
          if (v === '') onChange(null)
          else onChange(/^\d{1,3}$/.test(v) && Number(v) <= scale ? Number(v) : -1) // -1 — неверный ввод: сохранение заблокирует журнал
        }}
        className={cn(inputClass(invalid), 'w-28')}
      />
    </label>
  )
}
