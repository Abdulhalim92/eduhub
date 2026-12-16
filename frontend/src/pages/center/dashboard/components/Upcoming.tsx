/* Три ближайших занятия (время, группа, преподаватель, «через 30 мин» / «завтра, 10:00»). */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { groupUrl } from '@/features/cabinet/group-url'
import type { UpcomingLesson } from '../api/types'

export function Upcoming({ items }: { items: UpcomingLesson[] | null }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  return (
    <Panel className="flex flex-col gap-3 p-5 lg:col-span-5" aria-labelledby="upcoming-title">
      <h2 id="upcoming-title" className="text-sm font-bold text-heading">
        {t('dashboard.upcoming')}
      </h2>
      {items === null ? (
        <p className="text-xs text-slate-400">{t('dashboard.upcomingNoData')}</p>
      ) : items.length === 0 ? (
        <p className="text-xs text-slate-400">{t('dashboard.upcomingEmpty')}</p>
      ) : (
        <ul className="flex flex-col gap-2.5">
          {items.map(u => (
            <li key={`${u.groupId}-${u.start}-${u.when}`} className="flex items-center justify-between gap-3 rounded-xl border border-slate-200 px-3 py-2.5 text-xs">
              <div className="min-w-0">
                <Link to={groupUrl(u.groupId, search)} className="block truncate font-semibold text-heading hover:text-brand">
                  {u.group}
                </Link>
                <div className="text-[11px] text-slate-500">
                  {u.start}–{u.end} · {u.teacher}
                </div>
              </div>
              <span className="shrink-0 rounded-full bg-brand-light px-2 py-0.5 text-[11px] font-semibold text-brand">{u.when}</span>
            </li>
          ))}
        </ul>
      )}
    </Panel>
  )
}
