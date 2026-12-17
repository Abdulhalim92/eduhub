/* Схемы зарплаты: преподаватель, группа (или «по умолчанию»), тип и условия. Действие — изменить условия. */
import { Pencil } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import type { SalaryScheme } from '../api/types'
import { schemeTerms } from './terms'

type Props = {
  items: SalaryScheme[] | undefined
  error: unknown
  onRetry: () => void
  teacher: (id: number) => string
  group: (id: number) => string
  writable: boolean
  onEdit: (s: SalaryScheme) => void
  emptyReset?: () => void
}

export function SchemesList({ items, error, onRetry, teacher, group, writable, onEdit, emptyReset }: Props) {
  const { t } = useTranslation()
  const columns: Column<SalaryScheme>[] = [
    { key: 'teacher', header: t('salary.columns.teacher'), card: 'title', className: 'font-semibold text-heading', cell: s => teacher(s.teacherId) },
    {
      key: 'group',
      header: t('salary.columns.group'),
      cell: s => (s.groupId ? group(s.groupId) : <StatusBadge tone="slate">{t('salary.byDefault')}</StatusBadge>),
    },
    { key: 'type', header: t('salary.columns.type'), cell: s => t(`salary.types.${s.type}`) },
    { key: 'terms', header: t('salary.columns.terms'), className: 'whitespace-normal! text-slate-600', cell: s => schemeTerms(t, s) },
  ]
  return (
    <DataTable
      data={items}
      columns={columns}
      rowKey={s => s.id}
      rowLabel={s => `${teacher(s.teacherId)} · ${s.groupId ? group(s.groupId) : t('salary.byDefault')}`}
      error={error}
      onRetry={onRetry}
      empty={{ text: t('salary.schemesEmpty'), onReset: emptyReset }}
      actions={writable ? s => [{ label: t('salary.menu.edit'), icon: Pencil, onSelect: () => onEdit(s) }] : undefined}
    />
  )
}
