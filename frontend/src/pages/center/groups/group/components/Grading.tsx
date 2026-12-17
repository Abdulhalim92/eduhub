/* Система оценивания группы: дни и время занятий, баллы за ДЗ и посещение в день, день и баллы за экзамен. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import type { Group, GroupOptions } from '../../api/types'

export function Grading({ g, days }: { g: Group; days: GroupOptions['days'] }) {
  const { t } = useTranslation()
  const stat = (label: string, value: string | number, sub: string) => (
    <div className="rounded-xl border border-slate-200 p-4">
      <div className="text-[11px] text-slate-500">{label}</div>
      <div className="mt-1 text-2xl font-extrabold text-heading">{value}</div>
      <div className="mt-0.5 text-[11px] text-slate-400">{sub}</div>
    </div>
  )
  return (
    <Panel className="flex flex-col gap-4 p-5 sm:p-6" aria-labelledby="grading-title">
      <div>
        <h2 id="grading-title" className="text-sm font-bold text-heading">
          {t('groups.page.grading')}
        </h2>
        <p className="mt-0.5 text-[11px] text-slate-500">{t('groups.page.gradingSub')}</p>
      </div>
      <ul className="flex flex-wrap gap-2" aria-label={t('groups.page.days')}>
        {g.days.map(i => (
          <li key={i} className="rounded-full bg-slate-100 px-2.5 py-1 text-[11px] font-semibold text-slate-700">
            {days[i] ?? i}
          </li>
        ))}
        <li className="rounded-full bg-brand-light px-2.5 py-1 text-[11px] font-semibold text-brand">
          {g.startTime}–{g.endTime}
        </li>
      </ul>
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-4">
        {stat(t('groups.page.hw'), g.hwPoints, t('groups.page.points', { count: g.hwPoints }))}
        {stat(t('groups.page.visit'), g.visitPoints, t('groups.page.points', { count: g.visitPoints }))}
        {stat(t('groups.page.examDay'), g.examDayLabel, t('groups.page.weekly'))}
        {stat(t('groups.page.exam'), g.examPoints, t('groups.page.points', { count: g.examPoints }))}
      </div>
    </Panel>
  )
}
