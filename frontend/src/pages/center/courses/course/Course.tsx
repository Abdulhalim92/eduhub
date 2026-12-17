/* Страница курса в кабинете центра: купленный — только просмотр программы (PLT-MKT-100, критерий 2), собственный — правка
   данных и программы. Права — с сервера (canEdit, kind). */
import { ArrowLeft, Pencil } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatTile } from '@/global/components/StatTile'
import { StatusBadge } from '@/global/components/StatusBadge'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetCourseQuery, useUpdateCourseMutation } from '@/features/course/api/courseApi'
import { EditCourseDialog } from '@/features/course/dialogs'
import { Program } from '@/features/course/Program'
import { formatNumber } from '@/lib/format'
import { useGetCatalogQuery } from '../api/coursesApi'

export function Course() {
  const { t } = useTranslation()
  const { center, search } = useCabinet()
  const id = Number(useParams().courseId)
  const { data: view, error, refetch } = useGetCourseQuery(id, { skip: !id })
  const [editing, setEditing] = useState(false)
  const [update, { isLoading }] = useUpdateCourseMutation()
  const directions = useGetCatalogQuery(center?.id ?? 0, { skip: !center }).data?.directions ?? []
  const c = view?.course

  return (
    <Page
      title={c?.title ?? t('screens.center.course')}
      subtitle={c ? `${c.direction} · ${t(`centerCourses.kind.${view!.kind}`)}` : undefined}
      actions={
        view?.canEdit && (
          <Button variant="outline" size="lg" onClick={() => setEditing(true)}>
            <Pencil aria-hidden />
            {t('course.edit.open')}
          </Button>
        )
      }
    >
      <Link to={`/center/courses${search}${search ? '&' : '?'}tab=${view?.kind === 'own' ? 'own' : 'methods'}`} className="inline-flex w-fit items-center gap-2 text-xs font-semibold text-slate-500 hover:text-brand">
        <ArrowLeft className="size-3.5" aria-hidden />
        {t('centerCourses.back')}
      </Link>
      {error && !view ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !view || !c ? (
        <div className="h-64 animate-pulse rounded-2xl bg-slate-100" aria-busy />
      ) : (
        <>
          {!view.canEdit && <StatusBadge tone="slate">{t('centerCourses.readOnly')}</StatusBadge>}
          <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
            <StatTile label={t('centerCourses.stats.modules')} value={formatNumber(view.stats.modules)} sub={t('centerCourses.stats.program')} />
            <StatTile label={t('centerCourses.stats.lessons')} value={formatNumber(view.stats.lessons)} sub={t('centerCourses.stats.program')} />
            <StatTile label={t('centerCourses.stats.materials')} value={formatNumber(view.stats.materials)} sub={t('centerCourses.stats.files')} />
            <StatTile label={t('centerCourses.stats.tests')} value={formatNumber(view.stats.tests)} sub={t('centerCourses.stats.autocheck')} />
          </div>
          {c.description && <Panel className="p-5 text-xs leading-relaxed text-slate-600">{c.description}</Panel>}
          <Program view={view} />
          <EditCourseDialog
            course={c}
            directions={directions}
            open={editing}
            busy={isLoading}
            onClose={() => setEditing(false)}
            onSave={v => update({ id: c.id, ...v }).unwrap()}
          />
        </>
      )}
    </Page>
  )
}
