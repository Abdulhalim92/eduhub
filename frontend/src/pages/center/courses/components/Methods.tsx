/* «Мои методики»: курсы, переданные платформой (отозванные не показываются). Курс открывается для просмотра программы;
   если в курсе стало больше уроков, у центра остаётся версия на дату получения (BR-015). */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useGetCenterCoursesQuery } from '@/features/cabinet/api/cabinetApi'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatDay } from '@/lib/format'
import { CourseTile, TileGrid } from './CourseTile'

export function Methods({ centerId }: { centerId: number }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  const { data, error, refetch } = useGetCenterCoursesQuery(centerId)
  if (error && !data) return <Panel><QueryError error={error} onRetry={() => refetch()} /></Panel>
  if (!data) return <div className="h-48 animate-pulse rounded-2xl bg-slate-100" aria-busy />
  if (!data.items.length) return <Panel className="py-14 text-center text-xs text-slate-500">{t('centerCourses.methods.empty')}</Panel>
  return (
    <TileGrid>
      {data.items.map(a => {
        const c = a.course!
        return (
          <CourseTile
            key={a.id}
            title={c.title}
            cover={c.cover}
            to={`/center/courses/${c.id}${search}`}
            sub={
              <>
                {c.direction} · {t('centerCourses.methods.lessons', { count: a.version.lessons })} · {t('centerCourses.methods.since', { date: formatDay(a.grantedAt) })}
                {c.lessons > a.version.lessons && <span className="mt-1 block text-amber-700">{t('centerCourses.methods.newer', { count: c.lessons })}</span>}
              </>
            }
          />
        )
      })}
    </TileGrid>
  )
}
