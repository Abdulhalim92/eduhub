/* Расходы за месяц: дата, категория, сумма, комментарий, статус (сторнирован — с причиной). Действие — сторно. */
import { Undo2 } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatDay, formatMoney } from '@/lib/format'
import type { Expense } from '../api/types'

type Props = { items: Expense[] | undefined; error: unknown; onRetry: () => void; writable: boolean; onReverse: (e: Expense) => void }

export function ExpensesList({ items, error, onRetry, writable, onReverse }: Props) {
  const { t } = useTranslation()
  const columns: Column<Expense>[] = [
    { key: 'date', header: t('expenses.columns.date'), className: 'whitespace-nowrap text-slate-500', cell: e => formatDay(e.spentOn) },
    { key: 'category', header: t('expenses.columns.category'), card: 'title', className: 'font-semibold text-heading', cell: e => t(`expenses.categories.${e.category}`, { defaultValue: e.category }) },
    {
      key: 'amount',
      header: t('expenses.columns.amount'),
      align: 'right',
      cell: e => <span className={e.status === 'reversed' ? 'text-slate-400 line-through tabular-nums' : 'font-bold text-heading tabular-nums'}>{formatMoney(e.amount)}</span>,
    },
    { key: 'note', header: t('expenses.columns.note'), className: 'max-w-64 whitespace-normal! text-slate-600', cell: e => e.note || (e.recurringId ? t('expenses.fromRecurring') : '—') },
    {
      key: 'status',
      header: t('expenses.columns.status'),
      cell: e =>
        e.status === 'reversed' ? (
          <>
            <StatusBadge tone="rose">{t('expenses.status.reversed')}</StatusBadge>
            {e.reversalReason && <div className="mt-1 max-w-48 text-[11px] whitespace-normal text-rose-700">{e.reversalReason}</div>}
          </>
        ) : (
          <StatusBadge tone="emerald">{t('expenses.status.active')}</StatusBadge>
        ),
    },
  ]
  return (
    <DataTable
      data={items}
      columns={columns}
      rowKey={e => e.id}
      rowLabel={e => `${formatDay(e.spentOn)} · ${formatMoney(e.amount)}`}
      error={error}
      onRetry={onRetry}
      empty={{ text: t('expenses.empty') }}
      actions={writable ? e => (e.status === 'active' ? [{ label: t('expenses.menu.reverse'), hint: t('expenses.menu.reverseHint'), icon: Undo2, onSelect: () => onReverse(e) }] : []) : undefined}
    />
  )
}
