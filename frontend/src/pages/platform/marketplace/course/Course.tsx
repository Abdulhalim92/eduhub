/* Страница курса (PLT-MKT-020): шапка с действиями и вкладки «Обзор», «Программа и материалы», «Покупатели», «Заявки».
   Вкладка — в адресе (?tab=…), ссылку можно отправить. */
import { useTranslation } from 'react-i18next'
import { useParams } from 'react-router'
import { FilterChip } from '@/global/components/filters'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetCourseQuery } from '@/features/course/api/courseApi'
import { Buyers } from './components/Buyers'
import { Overview } from './components/Overview'
import { Program } from '@/features/course/Program'
import { Requests } from './components/Requests'
import { Header } from './Header'

const TABS = ['overview', 'program', 'buyers', 'requests'] as const

export function Course() {
  const { t } = useTranslation()
  const courseId = Number(useParams().courseId)
  const f = useUrlFilters({ tab: 'overview' }, { tab: TABS })
  const tab = f.values.tab as (typeof TABS)[number]
  const { data: view, error, refetch } = useGetCourseQuery(courseId)

  if (error && !view)
    return (
      <Panel>
        <QueryError error={error} onRetry={() => refetch()} />
      </Panel>
    )
  if (!view) return <div className="h-64 animate-pulse rounded-2xl bg-slate-100" aria-busy />

  const c = view.course
  return (
    <Page title={c.title} subtitle={`${c.direction} · ${t(`marketplace.statuses.${c.status}`)}`} actions={<Header view={view} />}>
      <div className="flex flex-wrap items-center gap-2" role="group" aria-label={t('course.tabs.label')}>
        {TABS.map(x => (
          <FilterChip key={x} active={tab === x} onClick={() => f.set('tab', x)}>
            {t(`course.tabs.${x}`)}
          </FilterChip>
        ))}
        {c.status === 'draft' && <StatusBadge tone="slate">{t('marketplace.statuses.draft')}</StatusBadge>}
      </div>
      {tab === 'overview' && <Overview view={view} />}
      {tab === 'program' && <Program view={view} />}
      {tab === 'buyers' && <Buyers courseId={c.id} />}
      {tab === 'requests' && <Requests courseId={c.id} />}
    </Page>
  )
}
