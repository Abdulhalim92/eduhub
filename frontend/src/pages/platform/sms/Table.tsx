/* История продаж SMS-пакетов (PLT-SMS-030): центр, пакет, дата, остаток, сумма, статус. Клик по строке — страница центра. Страницы — на сервере. */
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import type { SmsSale } from '@/features/sms/api/types'
import { formatDay, formatMoney, formatNumber } from '@/lib/format'
import { Remaining, SaleCenter, SaleStatus } from './components/cells'
import { useSales, type SmsFilters } from './use-sms-filters'

export function Table({ filters: f }: { filters: SmsFilters }) {
  const { t } = useTranslation()
  const query = useSales(f)
  const data = query.data
  const navigate = useNavigate()

  const columns: Column<SmsSale>[] = [
    { key: 'center', header: t('smsBilling.columns.center'), card: 'title', className: 'min-w-40 whitespace-normal!', cell: s => <SaleCenter s={s} /> },
    { key: 'package', header: t('smsBilling.columns.package'), cell: s => t('smsBilling.packageName', { value: formatNumber(s.sms) }) },
    { key: 'date', header: t('smsBilling.columns.date'), cell: s => formatDay(s.boughtAt) },
    { key: 'remaining', header: t('smsBilling.columns.remaining'), cell: s => <Remaining s={s} /> },
    { key: 'amount', header: t('smsBilling.columns.amount'), align: 'right', cell: s => <span className="font-semibold tabular-nums">{formatMoney(s.price)}</span> },
    { key: 'status', header: t('smsBilling.columns.status'), className: 'max-w-48 whitespace-normal!', cell: s => <SaleStatus s={s} /> },
  ]

  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data?.items}
          columns={columns}
          rowKey={s => s.id}
          rowLabel={s => `${s.center} · ${s.id}`}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: t('smsBilling.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          refreshing={isShowingPrevious(query)}
          onRowClick={s => navigate(`/platform/centers/${s.centerId}`)}
        />
      </div>
      {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
    </>
  )
}
