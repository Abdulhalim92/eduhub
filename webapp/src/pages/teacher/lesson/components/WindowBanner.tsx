/* Окно отметок (BR-046) по ответу сервера: не начато или закрыто — только чтение; завершено, но окно открыто — до какого времени. */
import { Info, Lock } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import type { Lesson } from '../../api/types'
import { clockAt } from '../../lib/time'

export function WindowBanner({ lesson }: { lesson: Lesson }) {
  const { t } = useTranslation()
  if (lesson.editable) {
    if (!lesson.editableUntil) return null
    return (
      <p className="flex items-center gap-2 rounded-xl border border-brand/20 bg-brand-subtle px-4 py-3 text-xs text-brand-dark">
        <Info className="size-4 shrink-0" aria-hidden />
        {t('teacher.lesson.openUntil', { time: clockAt(lesson.editableUntil) })}
      </p>
    )
  }
  const text = lesson.startedAt
    ? t('teacher.lesson.roClosed', { time: lesson.editableUntil ? clockAt(lesson.editableUntil) : '—' })
    : t('teacher.lesson.roNotStarted')
  return (
    <p role="status" className="flex items-center gap-2 rounded-xl border border-slate-200 bg-slate-100 px-4 py-3 text-xs text-slate-700">
      <Lock className="size-4 shrink-0" aria-hidden />
      {text}
    </p>
  )
}
