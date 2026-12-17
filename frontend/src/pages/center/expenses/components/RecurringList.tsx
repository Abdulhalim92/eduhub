/* Регулярные расходы (аренда, связь …): категория, сумма, комментарий, статус; «Выключить» и «Провести за месяц». */
import { PowerOff } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatMoney } from '@/lib/format'
import { useDisableRecurringMutation, useGetRecurringQuery } from '../api/expensesApi'
import type { Recurring } from '../api/types'

export function RecurringList({ centerId, writable }: { centerId: number; writable: boolean }) {
  const { t } = useTranslation()
  const query = useGetRecurringQuery(centerId)
  const [disable] = useDisableRecurringMutation()
  const off = async (r: Recurring) => {
    try {
      await disable({ centerId, id: r.id }).unwrap()
      toast.success(t('expenses.recurringDisabled'))
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }
  const columns: Column<Recurring>[] = [
    { key: 'category', header: t('expenses.columns.category'), card: 'title', className: 'font-semibold text-heading', cell: r => t(`expenses.categories.${r.category}`, { defaultValue: r.category }) },
    { key: 'amount', header: t('expenses.columns.monthly'), align: 'right', cell: r => <span className="font-bold tabular-nums">{formatMoney(r.amount)}</span> },
    { key: 'note', header: t('expenses.columns.note'), className: 'text-slate-600', cell: r => r.note || '—' },
    { key: 'status', header: t('expenses.columns.status'), cell: r => <StatusBadge tone={r.active ? 'emerald' : 'slate'}>{r.active ? t('expenses.status.on') : t('expenses.status.off')}</StatusBadge> },
  ]
  return (
    <DataTable
      data={query.data}
      columns={columns}
      rowKey={r => r.id}
      rowLabel={r => t(`expenses.categories.${r.category}`, { defaultValue: r.category })}
      error={query.error}
      onRetry={query.refetch}
      empty={{ text: t('expenses.recurringEmpty') }}
      actions={writable ? r => (r.active ? [{ label: t('expenses.menu.disable'), icon: PowerOff, onSelect: () => off(r) }] : []) : undefined}
    />
  )
}
