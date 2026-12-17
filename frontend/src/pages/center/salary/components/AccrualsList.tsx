/* Ведомость начислений: дата занятия, преподаватель, схема, расчёт, сумма. Начисления создаёт сервер при проведении занятия. */
import { useTranslation } from 'react-i18next'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatDateTime, formatMoney } from '@/lib/format'
import type { SalaryAccrual } from '../api/types'

type Props = { items: SalaryAccrual[] | undefined; error: unknown; onRetry: () => void; teacher: (id: number) => string; emptyReset?: () => void }

export function AccrualsList({ items, error, onRetry, teacher, emptyReset }: Props) {
  const { t } = useTranslation()
  const columns: Column<SalaryAccrual>[] = [
    { key: 'at', header: t('salary.columns.at'), className: 'whitespace-nowrap text-slate-500 tabular-nums', cell: a => formatDateTime(a.at) },
    { key: 'teacher', header: t('salary.columns.teacher'), card: 'title', className: 'font-semibold text-heading', cell: a => teacher(a.teacherId) },
    {
      key: 'detail',
      header: t('salary.columns.detail'),
      className: 'whitespace-normal! text-slate-600',
      cell: a => (
        <>
          <div>{t(`salary.types.${a.schemeType}`)}</div>
          <div className="text-[11px] text-slate-400">{a.detail}</div>
        </>
      ),
    },
    { key: 'amount', header: t('salary.columns.amount'), align: 'right', className: 'font-bold text-heading tabular-nums', cell: a => formatMoney(a.amount) },
  ]
  return (
    <DataTable
      data={items}
      columns={columns}
      rowKey={a => a.id}
      rowLabel={a => `${formatDateTime(a.at)} · ${teacher(a.teacherId)} · ${formatMoney(a.amount)}`}
      error={error}
      onRetry={onRetry}
      empty={{ text: t('salary.accrualsEmpty'), onReset: emptyReset }}
    />
  )
}
