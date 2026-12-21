/* Страница центра (PLT-CTR-010): открывается кликом по строке реестра. Шапка с главным действием «Войти в кабинет»,
   плитки, лимиты тарифа, риск оттока и все действия с центром — окна общие с реестрами (useCenterActions). */
import { ArrowLeft } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { isApiError } from '@/api/errors'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useCenterActions } from '@/features/centers/use-center-actions'
import { ActionsCard } from './components/ActionsCard'
import { CenterHeader } from './components/CenterHeader'
import { CenterTiles } from './components/CenterTiles'
import { LimitsCard } from './components/LimitsCard'
import { RiskCard } from './components/RiskCard'
import { useGetCenterQuery } from './api/centerApi'

export function CenterPage() {
  const { t } = useTranslation()
  const id = Number(useParams().centerId)
  const valid = Number.isInteger(id) && id > 0
  const query = useGetCenterQuery(id, { skip: !valid })
  const actions = useCenterActions()
  const c = query.data

  const back = (
    <Link to="/platform/centers" className="inline-flex items-center gap-1.5 self-start text-xs font-semibold text-slate-500 hover:text-brand">
      <ArrowLeft className="size-3.5" aria-hidden />
      {t('centerPage.back')}
    </Link>
  )

  if (!valid || (query.error && isApiError(query.error) && query.error.code === 'NOT_FOUND'))
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel className="p-8 text-center text-sm text-slate-500">{t('centerPage.notFound')}</Panel>
      </div>
    )
  if (query.error && !c)
    return (
      <div className="flex flex-col gap-4">
        {back}
        <QueryError error={query.error} onRetry={query.refetch} />
      </div>
    )
  if (!c) return <PageSkeleton />

  return (
    <div className="flex flex-col gap-4 sm:gap-5">
      {back}
      <CenterHeader c={c} onEnter={() => actions.enter(c)} />
      <CenterTiles c={c} onFinance={() => actions.item.finance(c).onSelect()} />
      <div className="grid grid-cols-1 gap-4 sm:gap-5 xl:grid-cols-[3fr_2fr]">
        <LimitsCard c={c} onChangePlan={c.status === 'blocked' ? null : () => actions.openPlanChange(c)} />
        <RiskCard c={c} />
      </div>
      <ActionsCard c={c} actions={actions} />
      {actions.ui}
    </div>
  )
}

function PageSkeleton() {
  return (
    <div className="flex animate-pulse flex-col gap-5" aria-busy>
      <div className="h-4 w-32 rounded bg-slate-200" />
      <div className="h-28 rounded-2xl bg-white/70" />
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
        {[0, 1, 2, 3].map(i => (
          <div key={i} className="h-28 rounded-2xl bg-white/70" />
        ))}
      </div>
      <div className="h-56 rounded-2xl bg-white/70" />
    </div>
  )
}
