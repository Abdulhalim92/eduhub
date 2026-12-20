/* «Оплата и баллы» ученика (LRN-PRN-030, BR-036): баллы, долг, оплаченные занятия; начисления по месяцам с оплатой баллами,
   квитанции и история баллов. Деньгами ученик не платит — платёж вносит центр. Вкладка — в адресе (?tab=receipts). */
import { useTranslation } from 'react-i18next'
import { Segmented } from '@/global/components/Segmented'
import { StatTile } from '@/global/components/StatTile'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { formatMoney, formatNumber } from '@/lib/format'
import { useMyChargesQuery, useMyFinanceQuery, useMyPointsQuery } from '../api/studentApi'
import { debtOf } from '../lib/charges'
import { Charges } from './components/Charges'
import { PointsHistory } from './components/PointsHistory'
import { Receipts } from './components/Receipts'

const TABS = ['charges', 'receipts', 'history'] as const
type Tab = (typeof TABS)[number]

export function Finance() {
  const { t } = useTranslation()
  const filters = useUrlFilters({ tab: 'charges', show: 'all' }, { tab: TABS, show: ['all', 'due'] })
  const tab = filters.values.tab as Tab
  const points = useMyPointsQuery()
  const charges = useMyChargesQuery()
  const finance = useMyFinanceQuery()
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
          sub={debt && debt.amount === 0 ? t('student.finance.noDebt') : t('student.finance.debtSub')}
        />
        <div className="col-span-2 lg:col-span-1">
          <StatTile label={t('student.finance.lessonsPaid')} value={finance.data ? formatNumber(finance.data.lessonsPaid) : dash} sub={t('student.finance.lessonsPaidSub')} />
        </div>
      </div>

      <Segmented<Tab>
        label={t('student.finance.sections')}
        value={tab}
        onChange={v => filters.set('tab', v)}
        options={[
          { value: 'charges', label: t('student.finance.charges') },
          { value: 'receipts', label: t('student.finance.receipts') },
          { value: 'history', label: t('student.finance.history') },
        ]}
      />

      {tab === 'charges' && <Charges q={charges} balance={points.data?.balance ?? 0} filters={filters} />}
      {tab === 'receipts' && <Receipts q={finance} page={filters.page} onPage={filters.setPage} />}
      {tab === 'history' && <PointsHistory q={points} page={filters.page} onPage={filters.setPage} />}
    </div>
  )
}

export type FinanceFilters = ReturnType<typeof useUrlFilters<'tab' | 'show'>>
