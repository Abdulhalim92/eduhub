/* «Оплата и баллы» ученика и родителя (LRN-PRN-030, BR-036): баллы, долг, оплаченные занятия; начисления по месяцам с оплатой
   баллами, квитанции и история баллов. Вкладка — в адресе (?tab=receipts). Данные и отправка оплаты — параметрами: свой
   кабинет ученика или ребёнок родителя. Ученик деньгами не платит (BR-036); родитель передаёт действия по месяцу (оплата
   картой, заявка о переводе) и вкладку заявок (extra). */
import { ChevronRight, Gift } from 'lucide-react'
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Segmented } from '@/global/components/Segmented'
import { StatTile } from '@/global/components/StatTile'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { formatMoney, formatNumber } from '@/lib/format'
import { debtOf } from '../lib/charges'
import type { Charge, FinanceResponse, PointsResponse } from '../types'
import { Charges } from './Charges'
import type { PayPoints } from './PayPointsDialog'
import { PointsHistory } from './PointsHistory'
import { Receipts } from './Receipts'

const TABS = ['charges', 'receipts', 'history', 'transfers'] as const
type Tab = (typeof TABS)[number]

type Q<T> = { data?: T; error?: unknown; refetch: () => unknown }

type Props = {
  points: Q<PointsResponse>
  charges: Q<Charge[]>
  finance: Q<FinanceResponse>
  pay: PayPoints
  /** Подсказка над начислениями: как оплатить месяц. */
  payHint?: string
  /** Подпись под долгом, если он есть. */
  debtHint?: string
  chargeActions?: (c: Charge) => ReactNode
  /** Ссылка на «Награды»: баллы обмениваются на награды центра (CTR-CIN-020). */
  rewardsTo: string
  /** Дополнительная вкладка (у родителя — заявки о переводе): подпись и содержимое (получает номер страницы). */
  extra?: { label: string; render: (page: number, onPage: (p: number) => void) => ReactNode }
}

export function FinanceView({ points, charges, finance, pay, payHint, debtHint, chargeActions, rewardsTo, extra }: Props) {
  const { t } = useTranslation()
  const filters = useUrlFilters({ tab: 'charges', show: 'all' }, { tab: TABS, show: ['all', 'due'] })
  const tab = (filters.values.tab === 'transfers' && !extra ? 'charges' : filters.values.tab) as Tab
  const debt = charges.data ? debtOf(charges.data) : undefined
  const dash = '—'

  return (
    <div className="flex flex-col gap-4">
      <div className="grid grid-cols-2 gap-3 lg:grid-cols-3">
        <StatTile label={t('student.finance.points')} value={points.data ? formatNumber(points.data.balance) : dash} sub={t('student.finance.pointsSub')} />
        <StatTile
          label={t('student.finance.debt')}
          value={debt ? formatMoney(debt.amount) : dash}
          valueClassName={debt && debt.amount > 0 ? 'text-rose-600' : undefined}
          sub={debt && debt.amount === 0 ? t('student.finance.noDebt') : (debtHint ?? t('student.finance.debtSub'))}
        />
        <div className="col-span-2 lg:col-span-1">
          <StatTile label={t('student.finance.lessonsPaid')} value={finance.data ? formatNumber(finance.data.lessonsPaid) : dash} sub={t('student.finance.lessonsPaidSub')} />
        </div>
      </div>

      <Link
        to={rewardsTo}
        className="flex items-center gap-3 rounded-2xl border border-slate-200 bg-white px-4 py-3 text-sm font-semibold text-heading transition hover:border-brand/40"
      >
        <Gift className="size-5 shrink-0 text-brand" aria-hidden />
        <span className="flex-1">{t('rewards.link')}</span>
        <ChevronRight className="size-4 text-slate-400" aria-hidden />
      </Link>

      <Segmented<Tab>
        label={t('student.finance.sections')}
        value={tab}
        onChange={v => filters.set('tab', v)}
        options={[
          { value: 'charges', label: t('student.finance.charges') },
          { value: 'receipts', label: t('student.finance.receipts') },
          { value: 'history', label: t('student.finance.history') },
          ...(extra ? [{ value: 'transfers' as const, label: extra.label }] : []),
        ]}
      />

      {tab === 'charges' && (
        <Charges q={charges} balance={points.data?.balance ?? 0} filters={filters} pay={pay} hint={payHint ?? t('student.finance.payHint')} actions={chargeActions} />
      )}
      {tab === 'receipts' && <Receipts q={finance} page={filters.page} onPage={filters.setPage} />}
      {tab === 'history' && <PointsHistory q={points} page={filters.page} onPage={filters.setPage} />}
      {tab === 'transfers' && extra?.render(filters.page, filters.setPage)}
    </div>
  )
}

export type FinanceFilters = ReturnType<typeof useUrlFilters<'tab' | 'show'>>
