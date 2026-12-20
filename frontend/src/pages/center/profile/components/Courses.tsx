/* Курсы центра: купленные методики (BR-014) и собственные курсы (BR-016) с обложками. */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetCenterCoursesQuery } from '@/features/cabinet/api/cabinetApi'
import { cabinetHref } from '@/features/cabinet/cabinet-href'
import { assetUrl } from '@/lib/assets'

type Item = { key: string; id: number; title: string; cover: string; sub: string }

export function Courses({ centerId }: { centerId: number }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  const { data, error, refetch } = useGetCenterCoursesQuery(centerId)
  const items: Item[] = data
    ? [
        ...data.items.map(a => ({ key: `a${a.id}`, id: a.course!.id, title: a.course!.title, cover: a.course!.cover, sub: t('profile.courses.purchased', { lessons: a.version.lessons }) })),
        ...data.own.map(c => ({ key: `o${c.id}`, id: c.id, title: c.title, cover: c.cover, sub: t('profile.courses.own', { lessons: c.lessons }) })),
      ]
    : []

  return (
    <Panel className="flex flex-col gap-4 p-5 sm:p-6" aria-labelledby="courses-title">
      <div className="flex items-center justify-between gap-2">
        <h2 id="courses-title" className="text-sm font-bold text-heading">
          {t('profile.courses.title')}
        </h2>
        <Link to={cabinetHref(search, '/center/courses')} className="text-xs font-semibold text-brand hover:underline">
          {t('profile.courses.all')}
        </Link>
      </div>
      {error && !data ? (
        <QueryError error={error} onRetry={() => refetch()} />
      ) : !data ? (
        <div className="h-24 animate-pulse rounded-xl bg-slate-100" aria-busy />
      ) : items.length === 0 ? (
        <p className="text-xs text-slate-400">{t('profile.courses.empty')}</p>
      ) : (
        <ul className="grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-3">
          {items.map(c => (
            <li key={c.key} className="flex items-center gap-3 rounded-xl border border-slate-200 p-2.5 transition hover:border-brand/30 hover:bg-brand-subtle/40">
              <div className="size-12 shrink-0 overflow-hidden rounded-lg bg-brand-light">
                {c.cover && <img src={assetUrl(c.cover)} alt="" loading="lazy" className="h-full w-full object-cover" />}
              </div>
              <div className="min-w-0 text-xs">
                <Link to={`/center/courses/${c.id}${search}`} className="line-clamp-2 font-semibold text-heading hover:text-brand">
                  {c.title}
                </Link>
                <div className="text-[11px] text-slate-500">{c.sub}</div>
              </div>
            </li>
          ))}
        </ul>
      )}
    </Panel>
  )
}
