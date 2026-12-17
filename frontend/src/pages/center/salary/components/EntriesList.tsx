/* Ручные записи зарплаты за месяц: дата, преподаватель, вид, причина, сумма со знаком (премия +, аванс и штраф −).
   Записи неизменяемы: сервер не даёт их править или удалять, ошибка исправляется встречной записью. */
import { useTranslation } from 'react-i18next'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatDateTime, formatSignedMoney } from '@/lib/format'
import type { SalaryEntry } from '../api/types'
import { entrySign } from './payroll'

const TONE: Record<SalaryEntry['kind'], BadgeTone> = { bonus: 'emerald', advance: 'slate', fine: 'rose' }

type Props = { items: SalaryEntry[] | undefined; error: unknown; onRetry: () => void; teacher: (id: number) => string; emptyReset?: () => void }

export function EntriesList({ items, error, onRetry, teacher, emptyReset }: Props) {
  const { t } = useTranslation()
  const columns: Column<SalaryEntry>[] = [
    { key: 'at', header: t('salary.columns.at'), className: 'whitespace-nowrap text-slate-500 tabular-nums', cell: e => formatDateTime(e.createdAt) },
    { key: 'teacher', header: t('salary.columns.teacher'), card: 'title', className: 'font-semibold text-heading', cell: e => teacher(e.teacherId) },
    { key: 'kind', header: t('salary.columns.kind'), cell: e => <StatusBadge tone={TONE[e.kind]}>{t(`salary.kinds.${e.kind}`)}</StatusBadge> },
    { key: 'reason', header: t('salary.columns.reason'), className: 'whitespace-normal! text-slate-600', cell: e => e.reason },
    { key: 'amount', header: t('salary.columns.amount'), align: 'right', className: 'font-bold text-heading tabular-nums', cell: e => formatSignedMoney(entrySign(e.kind) * e.amount) },
  ]
  return (
    <DataTable
      data={items}
      columns={columns}
      rowKey={e => e.id}
      rowLabel={e => `${teacher(e.teacherId)} · ${t(`salary.kinds.${e.kind}`)} · ${formatSignedMoney(entrySign(e.kind) * e.amount)}`}
      error={error}
      onRetry={onRetry}
      empty={{ text: t('salary.entries.empty'), onReset: emptyReset }}
    />
  )
}
