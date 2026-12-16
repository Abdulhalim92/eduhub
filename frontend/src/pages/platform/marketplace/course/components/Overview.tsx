/* «Обзор» (PLT-MKT-020): описание, состав программы, выручка, готовность к публикации (недостающее — с сервера, BR-013). */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { StatTile } from '@/global/components/StatTile'
import { formatMoney, formatNumber } from '@/lib/format'
import type { CourseView } from '../api/types'

export function Overview({ view }: { view: CourseView }) {
  const { t } = useTranslation()
  const { course: c, stats } = view
  const ready = c.publishBlockers.length === 0
  return (
    <div className="flex flex-col gap-5">
      <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
        <StatTile label={t('course.overview.modules')} value={formatNumber(stats.modules)} sub={t('course.overview.lessons', { count: stats.lessons })} />
        <StatTile label={t('course.overview.materials')} value={formatNumber(stats.materials)} sub={t('course.overview.tests', { count: stats.tests })} />
        <StatTile label={t('course.overview.buyers')} value={formatNumber(c.buyers)} sub={t('course.overview.buyersSub')} />
        <StatTile label={t('course.overview.revenue')} value={formatMoney(c.buyers * c.price)} sub={t('course.overview.revenueSub', { price: formatMoney(c.price) })} />
      </div>
      <Panel className="flex flex-col gap-3 p-5">
        <h2 className="text-sm font-bold text-heading">{t('course.overview.description')}</h2>
        <p className="text-xs leading-relaxed whitespace-pre-line text-slate-600">{c.description || t('course.overview.noDescription')}</p>
        <p className={ready ? 'text-xs font-medium text-emerald-600' : 'text-xs text-amber-700'}>
          {ready ? t('course.overview.ready') : t('marketplace.blockers', { value: c.publishBlockers.join(', ') })}
        </p>
      </Panel>
    </div>
  )
}
