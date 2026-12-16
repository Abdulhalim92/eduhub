/* Заявки на публикацию: филиал и адрес, координаты, языки описания, статус и дата, комментарий модерации.
   Возвращённую — «Исправить и отправить»; остальные открываются для просмотра. */
import { Eye, Pencil } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatDay } from '@/lib/format'
import type { BranchesResponse, BranchRequest } from './api/types'
import { BranchStatusBadge, Languages } from './components/cells'

type Props = { data: BranchesResponse | undefined; error: unknown; onRetry: () => void; onOpen: (r: BranchRequest) => void }

export function Table({ data, error, onRetry, onOpen }: Props) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const columns: Column<BranchRequest>[] = [
    {
      key: 'branch',
      header: t('branches.columns.branch'),
      card: 'title',
      className: 'min-w-52 whitespace-normal!',
      cell: r => (
        <>
          <div className="font-semibold text-heading">{r.branch}</div>
          <div className="text-[11px] text-slate-400">
            {r.address} · {r.city}
            {r.district && `, ${r.district}`}
          </div>
        </>
      ),
    },
    { key: 'gps', header: t('branches.columns.gps'), className: 'tabular-nums text-slate-600', cell: r => `${r.gps.lat.toFixed(4)}, ${r.gps.lng.toFixed(4)}` },
    { key: 'langs', header: t('branches.columns.langs'), cell: r => <Languages desc={r.desc} /> },
    {
      key: 'status',
      header: t('branches.columns.status'),
      cell: r => (
        <>
          <BranchStatusBadge status={r.status} />
          {r.submittedAt && <div className="mt-1 text-[11px] text-slate-400">{t('branches.sent', { date: formatDay(r.submittedAt) })}</div>}
        </>
      ),
    },
    {
      key: 'reason',
      header: t('branches.columns.reason'),
      className: 'min-w-48 whitespace-normal!',
      cell: r => (r.reason ? <span className={r.status === 'returned' ? 'text-amber-700' : 'text-rose-600'}>{r.reason}</span> : <span className="text-slate-300">—</span>),
    },
  ]
  const editable = center?.status === 'active'
  return (
    <DataTable
      data={data?.items}
      columns={columns}
      rowKey={r => r.id}
      rowLabel={r => r.branch}
      error={error}
      onRetry={onRetry}
      empty={{ text: t('branches.empty') }}
      onRowClick={onOpen}
      actions={r => [
        r.status === 'returned' && editable
          ? { label: t('branches.menu.fix'), hint: t('branches.menu.fixHint'), icon: Pencil, onSelect: () => onOpen(r) }
          : { label: t('branches.menu.open'), hint: t('branches.menu.openHint'), icon: Eye, onSelect: () => onOpen(r) },
      ]}
    />
  )
}
