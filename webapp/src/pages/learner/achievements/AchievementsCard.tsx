/* Достижения ученика (LRN-PRN-050, BR-052) на главной ученика и родителя: выдаёт система по итогам прошлого месяца
   по журналу, тестам и ДЗ. Новые месяцы сверху, внутри месяца — в порядке видов расчёта; по 10 на странице (сервер
   отдаёт список целиком). Пока достижений нет — короткая подсказка, когда они появятся. */
import { Award, BookCheck, CalendarCheck, GraduationCap, ListChecks, type LucideIcon } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { paginate } from '@/global/hooks/use-url-filters'
import { rankOf, valueLabel } from '@/lib/achievements'
import { useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'

/** Достижение ученика за месяц: value — средний балл, процент или число отметок в зависимости от вида. */
export interface MyAchievement {
  kind: string
  title: string
  /** YYYY-MM */
  period: string
  groupId: number
  groupName: string
  value: number
}

const ICON: Record<string, LucideIcon> = {
  best_grade: GraduationCap,
  best_tests: ListChecks,
  best_exams: Award,
  no_absences: CalendarCheck,
  best_homework: BookCheck,
}

type Q = { data?: MyAchievement[]; error?: unknown; refetch: () => unknown }

export function AchievementsCard({ q }: { q: Q }) {
  const { t, i18n } = useTranslation()
  const dates = useDates()
  const [page, setPage] = useState(1)
  const sorted = [...(q.data ?? [])].sort((a, b) => b.period.localeCompare(a.period) || rankOf(a.kind) - rankOf(b.kind) || a.groupId - b.groupId)
  const view = paginate(sorted, page, PAGE_SIZE)

  return (
    <Panel className="flex flex-col overflow-hidden">
      <div className="px-4 pt-4 sm:px-5 sm:pt-5">
        <h2 className="text-sm font-bold text-heading">{t('achievements.title')}</h2>
        <p className="text-[11px] text-slate-500">{t('achievements.hint')}</p>
      </div>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton />
      ) : view.total === 0 ? (
        <ListEmpty text={t('achievements.empty')} />
      ) : (
        <ul className="mt-2 divide-y divide-slate-100">
          {view.items.map(a => {
            const Icon = ICON[a.kind] ?? Award
            const v = valueLabel(a.kind, a.value, i18n.language)
            return (
              <li key={`${a.period}-${a.kind}-${a.groupId}`} className="flex items-center gap-3 px-4 py-3 sm:px-5">
                <span className="flex size-9 shrink-0 items-center justify-center rounded-full bg-amber-100 text-amber-700" aria-hidden>
                  <Icon className="size-4" />
                </span>
                <div className="min-w-0 flex-1">
                  <div className="truncate text-sm font-semibold text-heading">{t(`achievements.kind.${a.kind}`, { defaultValue: a.title })}</div>
                  <div className="truncate text-[11px] text-slate-500 first-letter:uppercase">
                    {t('achievements.meta', { month: dates.period(a.period), group: a.groupName })}
                  </div>
                </div>
                {v && <span className="shrink-0 text-xs font-bold text-heading">{t(`achievements.value.${v.key}`, { value: v.value })}</span>}
              </li>
            )
          })}
        </ul>
      )}
      <Pager page={view.page} total={view.total} onPage={setPage} />
    </Panel>
  )
}
