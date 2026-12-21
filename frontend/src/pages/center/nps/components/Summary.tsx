/* Итоги опроса: число ответов, средняя оценка, тревожные сигналы и распределение по звёздам (подписи — числами, не только цветом). */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { cabinetHref } from '@/features/cabinet/cabinet-href'
import { StatTile } from '@/global/components/StatTile'
import { formatNumber } from '@/lib/format'
import type { NpsSummary } from '../api/types'

export function Summary({ s }: { s: NpsSummary }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  const max = Math.max(1, ...s.distribution)
  return (
    <div className="grid grid-cols-1 gap-4 lg:grid-cols-12">
      <div className="grid grid-cols-3 gap-3 sm:gap-4 lg:col-span-7">
        <StatTile label={t('nps.tiles.count')} value={formatNumber(s.count)} sub={t('nps.tiles.countSub')} />
        <StatTile label={t('nps.tiles.avg')} value={s.count ? s.avgStars.toFixed(1).replace('.', ',') : '—'} sub={t('nps.tiles.avgSub')} />
        <StatTile label={t('nps.tiles.alerts')} value={formatNumber(s.alertCount)} sub={t('nps.tiles.alertsSub')} valueClassName={s.alertCount ? 'text-rose-600' : undefined} to={s.alertCount ? cabinetHref(search, '/center/nps', 'alertOnly=true') : undefined} />
      </div>
      <Panel className="flex flex-col gap-2 p-5 lg:col-span-5" aria-labelledby="nps-dist">
        <h2 id="nps-dist" className="text-sm font-bold text-heading">
          {t('nps.distribution')}
        </h2>
        <ul className="flex flex-col gap-1.5">
          {[4, 3, 2, 1, 0].map(i => (
            <li key={i} className="flex items-center gap-2 text-[11px]" aria-label={t('nps.starsCount', { stars: i + 1, count: s.distribution[i] ?? 0 })}>
              <span className="w-10 shrink-0 text-slate-500">{'★'.repeat(i + 1)}</span>
              <span className="h-2 flex-1 overflow-hidden rounded-full bg-slate-100">
                <span className={`block h-full rounded-full ${i <= 2 ? 'bg-amber-500' : 'bg-brand'}`} style={{ width: `${((s.distribution[i] ?? 0) / max) * 100}%` }} />
              </span>
              <span className="w-8 shrink-0 text-right tabular-nums text-slate-600">{s.distribution[i] ?? 0}</span>
            </li>
          ))}
        </ul>
      </Panel>
    </div>
  )
}
