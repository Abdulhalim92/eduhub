/* «Дашборд» кабинета центра (CTR-DSH-010): сводка по выбранному центру. Оплаты учеников сюда не выносятся (BR-022). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetDashboardQuery } from './api/dashboardApi'
import { Branches } from './components/Branches'
import { Kpi } from './components/Kpi'
import { LowFill } from './components/LowFill'
import { Upcoming } from './components/Upcoming'
import { Week } from './components/Week'

export function Dashboard() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const { data, error, refetch } = useGetDashboardQuery(center?.id ?? 0, { skip: !center })

  return (
    <Page title={t('dashboard.title')} subtitle={center ? t('dashboard.subtitle', { name: center.name }) : undefined}>
      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !data ? (
        <div className="h-64 animate-pulse rounded-2xl bg-slate-100" aria-busy />
      ) : (
        <>
          <Kpi k={data.kpis} />
          <div className="grid grid-cols-1 gap-5 lg:grid-cols-12">
            <Week week={data.week} />
            <Upcoming items={data.upcoming} />
          </div>
          <div className="grid grid-cols-1 gap-5 lg:grid-cols-2">
            <LowFill items={data.lowFill} />
            <Branches items={data.branches} />
          </div>
        </>
      )}
    </Page>
  )
}
