/* Карточка курса (PLT-MKT-010): обложка, направление, название, уроки и тесты, статус, цена, покупатели.
   Клик по карточке — страница курса; меню — цена, публикация или снятие с публикации. */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { RowActions, type RowAction } from '@/global/components/RowActions'
import { StatusBadge } from '@/global/components/StatusBadge'
import { assetUrl } from '@/lib/assets'
import { formatMoney } from '@/lib/format'
import type { Course } from '../api/types'
import { courseUrl } from '../course-url'

export function CourseCard({ c, actions }: { c: Course; actions: RowAction[] }) {
  const { t } = useTranslation()
  return (
    <li>
      <article aria-label={c.title} className="flex h-full flex-col overflow-hidden rounded-2xl border border-slate-200/80 bg-card shadow-xs transition hover:border-brand/40">
        <Link to={courseUrl(c)} className="block aspect-video bg-slate-100" tabIndex={-1} aria-hidden>
          {c.cover && <img src={assetUrl(c.cover)} alt="" loading="lazy" className="h-full w-full object-cover" />}
        </Link>
        <div className="flex flex-1 flex-col gap-2 p-4">
          <div className="flex items-center justify-between gap-2">
            <span className="truncate text-[11px] font-semibold text-slate-500">{c.direction}</span>
            <StatusBadge tone={c.status === 'published' ? 'emerald' : 'slate'}>{t(`marketplace.statuses.${c.status}`)}</StatusBadge>
          </div>
          <h2 className="text-sm font-bold text-heading">
            <Link to={courseUrl(c)} className="hover:text-brand">
              {c.title}
            </Link>
          </h2>
          <p className="text-[11px] text-slate-500">{t('marketplace.content', { lessons: c.lessons, tests: c.tests })}</p>
          {c.status === 'draft' && c.publishBlockers.length > 0 && (
            <p className="text-[11px] text-amber-700">{t('marketplace.blockers', { value: c.publishBlockers.join(', ') })}</p>
          )}
          <div className="mt-auto flex items-center justify-between gap-2 pt-2">
            <div>
              <div className="text-base font-extrabold text-heading tabular-nums">{formatMoney(c.price)}</div>
              <div className="text-[11px] text-slate-400">{t('marketplace.buyers', { count: c.buyers })}</div>
            </div>
            <RowActions label={t('common.actionsFor', { name: c.title })} actions={actions} />
          </div>
        </div>
      </article>
    </li>
  )
}
