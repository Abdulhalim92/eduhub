/* «Мои курсы»: собственные курсы центра (BR-016) — видны только этому центру; программа правится на странице курса. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useGetCenterCoursesQuery } from '@/features/cabinet/api/cabinetApi'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { CourseTile, TileGrid } from './CourseTile'

export function OwnCourses({ centerId }: { centerId: number }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  const { data, error, refetch } = useGetCenterCoursesQuery(centerId)
  if (error && !data) return <Panel><QueryError error={error} onRetry={() => refetch()} /></Panel>
  if (!data) return <div className="h-48 animate-pulse rounded-2xl bg-slate-100" aria-busy />
  if (!data.own.length) return <Panel className="py-14 text-center text-xs text-slate-500">{t('centerCourses.own.empty')}</Panel>
  return (
    <TileGrid>
      {data.own.map(c => (
        <CourseTile
          key={c.id}
          title={c.title}
          cover={c.cover}
          to={`/center/courses/${c.id}${search}`}
          sub={`${c.direction} · ${t('centerCourses.methods.lessons', { count: c.lessons })} · ${t('centerCourses.own.tests', { count: c.tests })}`}
        />
      ))}
    </TileGrid>
  )
}
