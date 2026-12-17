/* Посещаемость по дням недели: столбики с процентом подписью (значение не только цветом).
   Сервер считает её по отметкам занятий за 7 дней; если отметок нет, все дни — 0, и вместо пустых столбиков показывается пояснение. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'

export function Week({ week }: { week: { day: string; percent: number }[] }) {
  const { t } = useTranslation()
  return (
    <Panel className="flex flex-col gap-4 p-5 lg:col-span-7" aria-labelledby="week-title">
      <h2 id="week-title" className="text-sm font-bold text-heading">
        {t('dashboard.week')}
      </h2>
      {week.every(d => d.percent === 0) ? (
        <p className="flex h-44 items-center justify-center rounded-xl border border-dashed border-slate-200 px-4 text-center text-xs text-slate-400">{t('dashboard.weekEmpty')}</p>
      ) : (
        <ul className="grid h-44 grid-cols-7 items-end gap-2">
          {week.map(d => (
            <li key={d.day} className="flex h-full flex-col items-center justify-end gap-1.5" aria-label={t('dashboard.weekDay', { day: d.day, pct: d.percent })}>
              <span className="text-[11px] font-semibold text-slate-600 tabular-nums">{d.percent}%</span>
              <div className="w-full max-w-10 rounded-t-lg bg-brand/80" style={{ height: `${Math.max(4, d.percent)}%` }} aria-hidden />
              <span className="text-[11px] text-slate-500">{d.day}</span>
            </li>
          ))}
        </ul>
      )}
    </Panel>
  )
}
