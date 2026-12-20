/* Правая колонка подключения: как центр появится в реестре и что даёт бесплатный тариф (из GET /plans). */
import { Gift } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { useGetPlansQuery } from '@/pages/platform/plans/api/plansApi'
import type { PlanModuleKey } from '@/pages/platform/plans/api/types'
import { centerInitials } from '@/features/centers/initials'
import { PlanTag } from '../../components/cells'

export function Preview({ name, city, owner }: { name: string; city: string; owner: string }) {
  const { t } = useTranslation()
  const freePlan = useGetPlansQuery().data?.plans.find(p => p.isFree)
  return (
    <Panel className="p-5">
      <h2 className="text-[11px] font-semibold tracking-wide text-slate-400 uppercase">{t('centerNew.preview.title')}</h2>
      <div className="mt-3 flex items-center gap-3">
        <div className="grid size-11 shrink-0 place-items-center rounded-xl bg-brand-light text-sm font-extrabold text-brand-dark" aria-hidden>
          {centerInitials(name) || '—'}
        </div>
        <div className="min-w-0">
          <div className="truncate text-sm font-semibold text-heading">{name.trim() || t('centerNew.preview.namePlaceholder')}</div>
          <div className="truncate text-[11px] text-slate-500">
            {city || t('centerNew.preview.cityPlaceholder')} · {owner.trim() || t('centerNew.preview.ownerPlaceholder')}
          </div>
        </div>
      </div>
      <div className="mt-3 flex items-center gap-2">
        {freePlan && <PlanTag plan={freePlan.name} />}
        <span className="inline-flex items-center gap-1.5 rounded-full border border-emerald-200 bg-emerald-50 px-2 py-0.5 text-[11px] font-semibold text-emerald-800">
          <span className="size-1.5 rounded-full bg-emerald-500" aria-hidden />
          {t('centerNew.preview.isNew')}
        </span>
      </div>
    </Panel>
  )
}

export function FreePlanCard() {
  const { t } = useTranslation()
  const plan = useGetPlansQuery().data?.plans.find(p => p.isFree)
  if (!plan) return null
  const modules = (Object.keys(plan.modules) as PlanModuleKey[]).filter(k => plan.modules[k])
  const row = (label: string, value: string, accent?: boolean) => (
    <div key={label} className="flex items-center justify-between gap-3 py-1">
      <dt className="text-slate-500">{label}</dt>
      <dd className={accent ? 'font-semibold text-emerald-700' : 'font-semibold text-heading'}>{value}</dd>
    </div>
  )
  return (
    <Panel className="p-5">
      <div className="flex items-start gap-3">
        <span className="grid size-9 shrink-0 place-items-center rounded-lg bg-emerald-50 text-emerald-700" aria-hidden>
          <Gift className="size-4" />
        </span>
        <div>
          <h2 className="text-sm font-bold text-heading">{t('centerNew.plan.title', { plan: plan.name })}</h2>
          <p className="text-[11px] text-slate-500">{t('centerNew.plan.free')}</p>
        </div>
      </div>
      <dl className="mt-3 text-xs">
        {row(t('centerNew.plan.staff'), t('centerNew.plan.upTo', { value: plan.limits.staff }))}
        {row(t('centerNew.plan.branches'), t('centerNew.plan.upTo', { value: plan.limits.branches }))}
        {row(t('centerNew.plan.storage'), t('centerNew.plan.gb', { value: plan.limits.storageGb }))}
        {modules.map(k => row(t(`modules.names.${k}`), t('centerNew.plan.on'), true))}
      </dl>
      <p className="mt-3 border-t border-slate-100 pt-3 text-[11px] text-slate-500">{t('centerNew.plan.note')}</p>
    </Panel>
  )
}
