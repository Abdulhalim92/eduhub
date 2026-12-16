/* Страница группы (CTR-GRP-010): курс, филиал, преподаватель, период, система оценивания и состав. Группа другого центра — «не найдена». */
import { ArrowLeft } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetGroupQuery } from '../api/groupsApi'
import { GroupStatusBadge } from '../components/cells'
import { Grading } from './components/Grading'
import { Info } from './components/Info'
import { Students } from './components/Students'
import { Header } from './Header'

export function Group() {
  const { t } = useTranslation()
  const { center, search } = useCabinet()
  const id = Number(useParams().groupId)
  const { data, error, refetch } = useGetGroupQuery({ centerId: center?.id ?? 0, id }, { skip: !center || !id })
  const g = data?.group

  return (
    <Page
      title={g?.name ?? t('screens.center.group')}
      subtitle={g ? `${g.course} · ${g.branch} · ${g.teacher}` : undefined}
      actions={data && <Header data={data} />}
    >
      <Link to={`/center/groups${search}`} className="inline-flex w-fit items-center gap-2 text-xs font-semibold text-slate-500 hover:text-brand">
        <ArrowLeft className="size-3.5" aria-hidden />
        {t('groups.page.back')}
      </Link>
      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !data || !g ? (
        <div className="h-64 animate-pulse rounded-2xl bg-slate-100" aria-busy />
      ) : (
        <>
          <div className="flex flex-wrap gap-2">
            <GroupStatusBadge status={g.status} />
            {g.lowFill && <StatusBadge tone="amber">{t('groups.page.lowFill')}</StatusBadge>}
          </div>
          <Info g={g} />
          <Grading g={g} days={data.options.days} />
          <Students data={data} />
        </>
      )}
    </Page>
  )
}
