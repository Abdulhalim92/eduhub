/* Журнал последних операций по балансу: дата, операция, сумма, баланс после. Записи неизменяемы (BR-010). */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatDateTime, formatMoney, formatSignedMoney } from '@/lib/format'
import { cn } from '@/lib/utils'
import type { SettlementLedgerItem } from '../api/types'

export function Ledger({ items }: { items: SettlementLedgerItem[] }) {
  const { t } = useTranslation()
  const columns: Column<SettlementLedgerItem>[] = [
    { key: 'at', header: t('finance.columns.date'), className: 'text-slate-500', cell: e => formatDateTime(e.at) },
    {
      key: 'op',
      header: t('finance.columns.operation'),
      card: 'title',
      cell: e => (
        <span>
          <span className="font-semibold text-heading">{t(`finance.types.${e.type}`, { defaultValue: e.type })}</span>
          {e.comment && <span className="block text-[11px] text-slate-400">{e.comment}</span>}
        </span>
      ),
    },
    {
      key: 'amount',
      header: t('finance.columns.amount'),
      align: 'right',
      cell: e => <span className={cn('font-bold tabular-nums', e.amount > 0 ? 'text-emerald-700' : 'text-heading')}>{formatSignedMoney(e.amount)}</span>,
    },
    { key: 'after', header: t('finance.columns.after'), align: 'right', className: 'tabular-nums text-slate-500', cell: e => formatMoney(e.balanceAfter) },
  ]
  return (
    <Panel className="overflow-hidden" aria-labelledby="ledger-title">
      <div className="border-b border-slate-100 px-4 py-4 sm:px-6">
        <h2 id="ledger-title" className="text-sm font-bold text-heading">
          {t('balance.ledger.title')}
        </h2>
      </div>
      <DataTable
        data={items}
        columns={columns}
        rowKey={e => `${e.at}|${e.amount}|${e.balanceAfter}`}
        rowLabel={e => `${formatDateTime(e.at)} · ${formatSignedMoney(e.amount)}`}
        empty={{ text: t('finance.ledgerEmpty') }}
        tableFrom="md"
      />
    </Panel>
  )
}
