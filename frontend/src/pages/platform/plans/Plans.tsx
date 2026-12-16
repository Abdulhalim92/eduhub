/* «Тарифы и лимиты» (PLT-TRF-010): карточки тарифов с ценой и лимитами, матрица функций, создание, изменение и архив.
   Прототип: src/js/views/platform/plans.js. Все проверки (название, цена, лимит не ниже использования, архив) — на сервере. */
import { Archive, ArchiveRestore, Plus, SlidersHorizontal } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { RowActions, type RowAction } from '@/global/components/RowActions'
import { StatusBadge } from '@/global/components/StatusBadge'
import { dataTableClass } from '@/global/components/table-styles'
import { Button } from '@/components/ui/button'
import { formatMoney } from '@/lib/format'
import { cn } from '@/lib/utils'
import { useGetPlansQuery, useUpdatePlanMutation } from './api/plansApi'
import type { Plan } from './api/types'
import { PLAN_MODULES } from './plan-modules'
import { PlanEditorDialog } from './components/PlanEditorDialog'

export function Plans() {
  const { t } = useTranslation()
  const { data, error, refetch } = useGetPlansQuery()
  const [updatePlan] = useUpdatePlanMutation()
  /** Открытый редактор: тариф или «новый»; null — закрыт. */
  const [editing, setEditing] = useState<Plan | 'new' | null>(null)

  const toggleArchive = (p: Plan) =>
    updatePlan({ id: p.id, active: !p.active })
      .unwrap()
      .then(
        () => toast.success(p.active ? t('plans.archived', { name: p.name }) : t('plans.restored', { name: p.name })),
        // тариф с центрами в архив не переносится — сервер объясняет почему (критерий 2)
        e => toast.error(errorMessage(e, t('common.saveError'))),
      )

  const menu = (p: Plan): RowAction[] => [
    { label: t('plans.edit'), hint: t('plans.editHint'), icon: SlidersHorizontal, onSelect: () => setEditing(p) },
    p.active
      ? {
          label: t('plans.archive'),
          hint: p.isFree ? t('plans.archiveFree') : p.centers ? t('plans.archiveBlocked', { count: p.centers }) : t('plans.archiveHint'),
          icon: Archive,
          onSelect: () => toggleArchive(p),
        }
      : { label: t('plans.restore'), hint: t('plans.restoreHint'), icon: ArchiveRestore, onSelect: () => toggleArchive(p) },
  ]

  return (
    <Page
      title={t('plans.title')}
      subtitle={t('plans.subtitle')}
      actions={
        <Button size="lg" onClick={() => setEditing('new')}>
          <Plus aria-hidden />
          {t('plans.create')}
        </Button>
      }
    >

      {error && !data ? (
        <Panel>
          <QueryError error={error} onRetry={() => refetch()} />
        </Panel>
      ) : !data ? (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4" aria-busy>
          {Array.from({ length: 4 }, (_, i) => (
            <div key={i} data-testid="skeleton-row" className="h-56 animate-pulse rounded-2xl bg-slate-100" />
          ))}
        </div>
      ) : (
        <>
          <p className="-mt-2 text-[11px] text-slate-500">
            {t('plans.summary', {
              active: data.summary.active,
              total: data.summary.total,
              paid: data.summary.paidCenters,
              mrr: formatMoney(data.summary.mrr),
            })}
          </p>

          {data.plans.length ? (
            <ul className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
              {data.plans.map(p => (
                <PlanCard key={p.id} p={p} menu={menu(p)} onEdit={() => setEditing(p)} />
              ))}
            </ul>
          ) : (
            <Panel className="py-14 text-center text-slate-400">{t('plans.empty')}</Panel>
          )}

          {data.summary.nearLimit > 0 && (
            <div className="flex flex-wrap items-center justify-between gap-3 rounded-2xl border border-amber-200 bg-amber-50 p-4 text-xs text-amber-900">
              <p>
                <strong>{t('plans.nearLimit', { count: data.summary.nearLimit })}</strong> {t('plans.nearLimitText')}
              </p>
              <Button asChild size="sm" variant="outline" className="border-amber-300 bg-white">
                <Link to="/platform/limits">{t('plans.nearLimitLink')} →</Link>
              </Button>
            </div>
          )}

          {data.active.length > 0 && <PlansMatrix plans={data.active} />}
        </>
      )}

      <PlanEditorDialog editing={editing} onClose={() => setEditing(null)} />
    </Page>
  )
}

function PlanCard({ p, menu, onEdit }: { p: Plan; menu: RowAction[]; onEdit: () => void }) {
  const { t } = useTranslation()
  const highlighted = p.badge === 'popular'
  return (
    <li>
      <article
        aria-label={p.name}
        className={cn(
          'relative flex h-full flex-col gap-3 overflow-hidden rounded-2xl border bg-card p-5 shadow-xs',
          highlighted ? 'border-brand' : 'border-slate-200/80',
          !p.active && 'opacity-60',
        )}
      >
        {highlighted && <div className="absolute inset-x-0 top-0 h-1.5 bg-brand" aria-hidden />}
        <div className="flex items-center justify-between gap-2">
          <h2 className={cn('rounded-lg px-3 py-1 text-xs font-semibold', highlighted ? 'bg-indigo-100 text-brand' : 'bg-slate-100 text-slate-700')}>
            {p.name}
          </h2>
          {!p.active ? (
            <StatusBadge tone="slate">{t('plans.badges.archived')}</StatusBadge>
          ) : p.badge ? (
            <StatusBadge tone={p.badge === 'popular' ? 'indigo' : 'slate'}>{t(`plans.badges.${p.badge}`)}</StatusBadge>
          ) : null}
        </div>
        <div className="whitespace-nowrap">
          <span className="text-2xl font-extrabold tracking-tight text-heading tabular-nums">{formatMoney(p.price)}</span>
          <span className="text-xs text-slate-400"> {t('plans.perMonth')}</span>
        </div>
        {/* каждый лимит не разрывается переносом: «10 / филиалов» на разных строках читается плохо */}
        <p className="text-xs text-slate-600">
          {[t('plans.staff', { count: p.limits.staff }), t('plans.storage', { value: p.limits.storageGb }), t('plans.branches', { count: p.limits.branches })].map(
            (part, i) => (
              <span key={part} className="whitespace-nowrap">
                {i > 0 && ' · '}
                {part}
              </span>
            ),
          )}
        </p>
        <p className="flex-1 text-[11px] text-slate-400">{t('plans.centers', { count: p.centers, mrr: formatMoney(p.mrr) })}</p>
        <div className="flex items-center gap-2">
          <Button variant="outline" className="flex-1 border-brand text-brand" onClick={onEdit}>
            {t('plans.edit')}
          </Button>
          <RowActions label={t('plans.actionsFor', { name: p.name })} actions={menu} />
        </div>
      </article>
    </li>
  )
}

/** Строки — лимиты и модули, столбцы — активные тарифы (критерий 3: новый тариф появляется и здесь). */
function PlansMatrix({ plans }: { plans: Plan[] }) {
  const { t } = useTranslation()
  const rows: { label: string; value: (p: Plan) => string | boolean }[] = [
    { label: t('plans.matrix.staff'), value: p => String(p.limits.staff) },
    { label: t('plans.matrix.storage'), value: p => t('plans.storage', { value: p.limits.storageGb }) },
    { label: t('plans.matrix.branches'), value: p => String(p.limits.branches) },
    ...PLAN_MODULES.map(k => ({ label: t(`plans.modules.${k}`), value: (p: Plan) => p.modules[k] })),
  ]
  return (
    <Panel className="overflow-hidden">
      <h2 className="border-b border-slate-100 px-6 py-4 text-base font-bold text-heading">{t('plans.matrix.title')}</h2>
      <div className="overflow-x-auto">
        <table className={cn(dataTableClass, 'min-w-xl')}>
          <thead>
            <tr>
              <th scope="col">{t('plans.matrix.feature')}</th>
              {plans.map(p => (
                <th key={p.id} scope="col" className="text-center">
                  {p.name}
                </th>
              ))}
            </tr>
          </thead>
          <tbody className="divide-y divide-slate-100 text-slate-800">
            {rows.map(r => (
              <tr key={r.label}>
                <th scope="row" className="py-3 font-normal">
                  {r.label}
                </th>
                {plans.map(p => {
                  const v = r.value(p)
                  return (
                    <td key={p.id} className="py-3 text-center font-semibold tabular-nums">
                      {typeof v === 'string' ? v : v ? <span className="text-brand">✓ {t('plans.matrix.yes')}</span> : <span className="text-slate-400">{t('plans.matrix.no')}</span>}
                    </td>
                  )
                })}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </Panel>
  )
}
