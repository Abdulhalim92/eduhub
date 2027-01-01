/* Баллы и долг на главной: обе плитки ведут в финансы своей роли. Данные — параметром (ученик или ребёнок родителя). */
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { errorMessage } from '@/api/errors'
import { Panel } from '@/global/components/Panel'
import { formatMoney, formatNumber } from '@/lib/format'
import { cn } from '@/lib/utils'
import type { Charge, PointsResponse } from '../types'
import { debtOf } from '../lib/charges'

type Q<T> = { data?: T; error?: unknown }

export function Summary({ points, charges, financeTo }: { points: Q<PointsResponse>; charges: Q<Charge[]>; financeTo: string }) {
  const { t } = useTranslation()
  const debt = charges.data ? debtOf(charges.data) : undefined

  return (
    <div className="grid grid-cols-2 gap-3">
      <Tile
        label={t('student.home.points')}
        loading={!points.data && !points.error}
        error={points.error && !points.data ? errorMessage(points.error, t('common.loadError')) : undefined}
        value={points.data ? formatNumber(points.data.balance) : ''}
        sub={t('student.home.pointsSub')}
        to={financeTo}
      />
      <Tile
        label={t('student.home.debt')}
        loading={!charges.data && !charges.error}
        error={charges.error && !charges.data ? errorMessage(charges.error, t('common.loadError')) : undefined}
        value={debt ? formatMoney(debt.amount) : ''}
        valueClassName={debt && debt.amount > 0 ? 'text-rose-600' : undefined}
        sub={!debt ? '' : debt.amount === 0 ? t('student.home.noDebt') : debt.overdue ? t('student.home.overdue') : t('student.home.debtSub', { count: debt.months })}
        subClassName={debt?.overdue ? 'font-semibold text-rose-600' : undefined}
        to={financeTo}
      />
    </div>
  )
}

function Tile(props: { to: string; label: string; value: string; sub: string; loading: boolean; error?: string; valueClassName?: string; subClassName?: string }) {
  let body: ReactNode
  if (props.error) body = <p className="mt-2 text-xs text-rose-600">{props.error}</p>
  else if (props.loading) body = <div className="mt-2 h-12 animate-pulse rounded-lg bg-slate-100" aria-busy />
  else
    body = (
      <>
        <div className={cn('mt-2 text-lg leading-tight font-extrabold text-heading tabular-nums sm:text-2xl', props.valueClassName)}>{props.value}</div>
        <div className={cn('mt-1.5 text-[11px] text-slate-500 sm:text-xs', props.subClassName)}>{props.sub}</div>
      </>
    )
  return (
    <Link to={props.to} className="block rounded-2xl outline-offset-2">
      <Panel className="h-full p-4 transition hover:border-brand/40 hover:shadow-sm sm:p-5">
        <div className="text-xs font-medium text-slate-500">{props.label}</div>
        {body}
      </Panel>
    </Link>
  )
}
