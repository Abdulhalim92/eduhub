/* «Должники» (CTR-ANL-010): ученики с долгом по всем месяцам — общий долг, из него просрочено, неоплаченных начислений.
   Порядок — с сервера; страницы на клиенте. */
import { useTranslation } from 'react-i18next'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { StatTile } from '@/global/components/StatTile'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { useNames } from '@/features/cabinet/use-names'
import { formatMoney, formatNumber } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import { paginate } from '@/global/hooks/use-url-filters'
import { useGetDebtorsQuery } from '../api/chargesApi'
import type { Debtor } from '../api/types'

export function Debtors({ centerId, page, onPage }: { centerId: number; page: number; onPage: (n: number) => void }) {
  const { t } = useTranslation()
  const names = useNames()
  const query = useGetDebtorsQuery(centerId)
  const items = query.data ?? []
  const view = paginate(items, page, PAGE_SIZE)
  const columns: Column<Debtor>[] = [
    { key: 'student', header: t('charges.columns.student'), card: 'title', className: 'font-semibold text-heading', cell: d => names.student(d.studentId, d.studentName) },
    { key: 'outstanding', header: t('charges.debtors.outstanding'), align: 'right', cell: d => <span className="font-bold tabular-nums text-heading">{formatMoney(d.outstanding)}</span> },
    { key: 'overdue', header: t('charges.debtors.overdue'), align: 'right', cell: d => <span className={d.overdue > 0 ? 'font-semibold text-rose-600 tabular-nums' : 'text-slate-400 tabular-nums'}>{formatMoney(d.overdue)}</span> },
    { key: 'charges', header: t('charges.debtors.charges'), align: 'right', className: 'tabular-nums text-slate-500', cell: d => formatNumber(d.charges) },
  ]
  return (
    <>
      <div className="grid grid-cols-1 gap-3 sm:grid-cols-3 sm:gap-4">
        <StatTile label={t('charges.debtors.count')} value={formatNumber(items.length)} sub={t('charges.debtors.countSub')} />
        <StatTile label={t('charges.debtors.outstanding')} value={formatMoney(items.reduce((s, d) => s + d.outstanding, 0))} sub={t('charges.debtors.allMonths')} />
        <StatTile label={t('charges.debtors.overdue')} value={formatMoney(items.reduce((s, d) => s + d.overdue, 0))} sub={t('charges.debtors.overdueSub')} valueClassName="text-rose-600" />
      </div>
      <Panel className="flex min-h-80 flex-col overflow-hidden">
        <div className="flex-1">
          <DataTable
            data={query.data ? view.items : undefined}
            columns={columns}
            rowKey={d => d.studentId}
            rowLabel={d => names.student(d.studentId, d.studentName)}
            error={query.error}
            onRetry={query.refetch}
            empty={{ text: t('charges.debtors.empty') }}
          />
        </div>
        {view.total > 0 && <Pager page={view.page} total={view.total} onPage={onPage} />}
      </Panel>
    </>
  )
}
