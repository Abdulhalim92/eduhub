/* Посещаемость по дням недели: столбики с процентом подписью (значение не только цветом). */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/components/Panel'

export function Week({ week }: { week: { day: string; percent: number }[] }) {
  const { t } = useTranslation()
  return (
    <Panel className="flex flex-col gap-4 p-5 lg:col-span-7" aria-labelledby="week-title">
      <h2 id="week-title" className="text-sm font-bold text-heading">
        {t('dashboard.week')}
      </h2>
      <ul className="grid h-44 grid-cols-7 items-end gap-2">
        {week.map(d => (
          <li key={d.day} className="flex h-full flex-col items-center justify-end gap-1.5" aria-label={t('dashboard.weekDay', { day: d.day, pct: d.percent })}>
            <span className="text-[11px] font-semibold text-slate-600 tabular-nums">{d.percent}%</span>
            <div className="w-full max-w-10 rounded-t-lg bg-brand/80" style={{ height: `${Math.max(4, d.percent)}%` }} aria-hidden />
            <span className="text-[11px] text-slate-500">{d.day}</span>
          </li>
        ))}
      </ul>
    </Panel>
  )
}
