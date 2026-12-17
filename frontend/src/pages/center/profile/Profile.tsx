/* «Профиль центра» (CTR-PRF-010): витрина выбранного центра. Только отображение: деньги и тариф меняет платформа (BR-022). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetProfileQuery } from './api/profileApi'
import { Balance } from './components/Balance'
import { Card } from './components/Card'
import { Courses } from './components/Courses'
import { Indicators } from './components/Indicators'
import { Plan } from './components/Plan'

export function Profile() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const { data, error, refetch } = useGetProfileQuery(center?.id ?? 0, { skip: !center })

  return (
    <Page title={t('profile.title')} subtitle={t('profile.subtitle')}>
      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !data ? (
        <div className="h-64 animate-pulse rounded-2xl bg-slate-100" aria-busy />
      ) : (
        <>
          <Indicators c={data.center} students={data.profile.students} usage={data.usage} />
          <div className="grid grid-cols-1 gap-5 lg:grid-cols-12">
            <div className="lg:col-span-7">
              <Card c={data.center} p={data.profile} />
            </div>
            <div className="flex flex-col gap-5 lg:col-span-5">
              <Plan c={data.center} usage={data.usage} roles={data.profile.staffRoles} />
              <Balance c={data.center} ledger={data.ledger} />
            </div>
          </div>
          <Courses centerId={data.center.id} />
        </>
      )}
    </Page>
  )
}
