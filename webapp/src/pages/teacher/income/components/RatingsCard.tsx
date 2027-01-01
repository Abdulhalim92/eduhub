/* Оценки учеников и родителей: средняя по занятиям и по курсам, без имён авторов (BR-051). Нет оценок — карточка не показывается. */
import { Star } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { useTeacherRatingsQuery } from '../../api/teacherApi'
import type { RatingAvg } from '../../api/types'

const avgText = (r: RatingAvg) => (r.avg === null ? '—' : r.avg.toLocaleString('ru-RU', { maximumFractionDigits: 1 }))

export function RatingsCard() {
  const { t } = useTranslation()
  const q = useTeacherRatingsQuery()
  const courses = (q.data?.courses ?? []).filter(c => c.count > 0)
  if (!q.data || (q.data.lessons.count === 0 && courses.length === 0)) return null
  const row = (label: string, r: RatingAvg, key: string) => (
    <li key={key} className="flex items-center justify-between gap-3 py-2">
      <span className="min-w-0 truncate text-xs text-slate-700">{label}</span>
      <span className="flex items-center gap-1 text-sm font-semibold text-heading tabular-nums">
        <Star className="size-4 fill-amber-400 text-amber-400" aria-hidden />
        {avgText(r)}
        <span className="text-[11px] font-normal text-slate-500">· {t('teacher.income.ratingsCount', { count: r.count })}</span>
      </span>
    </li>
  )
  return (
    <Panel className="p-4 sm:p-5">
      <h2 className="text-sm font-bold text-heading">{t('teacher.income.ratings')}</h2>
      <ul className="mt-2 divide-y divide-slate-100">
        {q.data.lessons.count > 0 && row(t('teacher.income.ratingsLessons'), q.data.lessons, 'lessons')}
        {courses.map(c => row(c.title, c, `c-${c.courseId}`))}
      </ul>
    </Panel>
  )
}
