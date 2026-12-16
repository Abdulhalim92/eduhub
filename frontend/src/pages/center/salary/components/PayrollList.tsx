/* Ведомость к выплате за месяц: начислено, премии, авансы, штрафы, итог и отметка выплаты по каждому преподавателю (CTR-PAY-030).
   Выплату отмечает владелец действующего центра; если после выплаты итог изменился (новая запись), это видно в строке. */
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatDay, formatMoney } from '@/lib/format'
import type { PayrollRow } from './payroll'

type Props = {
  rows: PayrollRow[] | undefined
  error: unknown
  onRetry: () => void
  teacher: (id: number) => string
  writable: boolean
  onPay: (row: PayrollRow) => void
  emptyReset?: () => void
}

/** Ноль — прочерк, иначе сумма с минусом для вычетов. */
const amount = (n: number, minus = false) => (n === 0 ? '—' : `${minus ? '−' : ''}${formatMoney(n)}`)

export function PayrollList({ rows, error, onRetry, teacher, writable, onPay, emptyReset }: Props) {
  const { t } = useTranslation()
  const columns: Column<PayrollRow>[] = [
    { key: 'teacher', header: t('salary.columns.teacher'), card: 'title', className: 'font-semibold text-heading', cell: r => teacher(r.teacherId) },
    { key: 'accrued', header: t('salary.payroll.accrued'), align: 'right', className: 'tabular-nums', cell: r => amount(r.accrued) },
    { key: 'bonus', header: t('salary.kinds.bonus'), align: 'right', className: 'tabular-nums text-emerald-700', cell: r => (r.bonus ? `+${formatMoney(r.bonus)}` : '—') },
    { key: 'advance', header: t('salary.kinds.advance'), align: 'right', className: 'tabular-nums text-slate-600', cell: r => amount(r.advance, true) },
    { key: 'fine', header: t('salary.kinds.fine'), align: 'right', className: 'tabular-nums text-rose-600', cell: r => amount(r.fine, true) },
    { key: 'net', header: t('salary.payroll.net'), align: 'right', className: 'font-bold text-heading tabular-nums', cell: r => formatMoney(r.net) },
    {
      key: 'status',
      header: t('salary.payroll.status'),
      cell: r =>
        r.payout ? (
          <div className="flex flex-col items-start gap-1">
            <StatusBadge tone="emerald">{t('salary.payroll.paid', { date: formatDay(r.payout.paidAt) })}</StatusBadge>
            {r.payout.amount !== r.net && (
              <span className="text-[11px] text-amber-700">{t('salary.payroll.changedAfter', { amount: formatMoney(r.payout.amount) })}</span>
            )}
          </div>
        ) : (
          <StatusBadge tone="slate">{t('salary.payroll.unpaid')}</StatusBadge>
        ),
    },
  ]
  return (
    <DataTable
      data={rows}
      columns={columns}
      rowKey={r => r.teacherId}
      rowLabel={r => `${teacher(r.teacherId)} · ${formatMoney(r.net)}`}
      error={error}
      onRetry={onRetry}
      empty={{ text: t('salary.payroll.empty'), onReset: emptyReset }}
      primaryAction={r =>
        writable && !r.payout && r.net > 0 ? (
          <Button size="sm" onClick={() => onPay(r)}>
            {t('salary.payroll.pay')}
          </Button>
        ) : null
      }
    />
  )
}
