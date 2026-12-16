/* «Покупатели» (PLT-MKT-110): центры с доступом — дата, основание, версия; отзыв доступа с причиной. */
import { UserX } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { formatDay } from '@/lib/format'
import { useGetBuyersQuery, useRevokeAccessMutation } from '../api/courseApi'
import type { Buyer } from '../api/types'
import { ReasonDialog } from './dialogs'

export function Buyers({ courseId }: { courseId: number }) {
  const { t } = useTranslation()
  const { data, error, refetch } = useGetBuyersQuery(courseId)
  const [revokeAccess, { isLoading: busy }] = useRevokeAccessMutation()
  const [revoking, setRevoking] = useState<Buyer | null>(null)

  const columns: Column<Buyer>[] = [
    {
      key: 'center',
      header: t('course.buyers.center'),
      card: 'title',
      cell: b => (
        <>
          <div className="font-semibold text-heading">{b.centerName}</div>
          <div className="text-[11px] text-slate-400">{b.city}</div>
        </>
      ),
    },
    { key: 'date', header: t('course.buyers.date'), cell: b => formatDay(b.grantedAt) },
    {
      key: 'source',
      header: t('course.buyers.source'),
      className: 'max-w-56 whitespace-normal!',
      cell: b => (
        <>
          <div>{t(`course.buyers.sources.${b.source}`)}</div>
          <div className="text-[11px] text-slate-400">{b.invoiceId ?? b.reason}</div>
        </>
      ),
    },
    { key: 'version', header: t('course.buyers.version'), cell: b => (b.version ? t('course.buyers.versionValue', b.version) : '—') },
    {
      key: 'status',
      header: t('course.buyers.status'),
      className: 'max-w-48 whitespace-normal!',
      cell: b => (
        <div className="flex flex-col items-start gap-1">
          <StatusBadge tone={b.status === 'active' ? 'emerald' : 'slate'}>{t(`course.buyers.statuses.${b.status}`)}</StatusBadge>
          {b.status === 'revoked' && b.revokeReason && <span className="text-[11px] text-slate-400">{b.revokeReason}</span>}
        </div>
      ),
    },
  ]

  return (
    <Panel className="overflow-hidden">
      <DataTable
        data={data}
        columns={columns}
        rowKey={b => b.id}
        rowLabel={b => b.centerName}
        error={error}
        onRetry={refetch}
        empty={{ text: t('course.buyers.empty') }}
        actions={b => (b.status === 'active' ? [{ label: t('course.buyers.revoke'), hint: t('course.buyers.revokeHint'), icon: UserX, onSelect: () => setRevoking(b) }] : [])}
        tableFrom="lg"
      />
      <ReasonDialog
        open={!!revoking}
        title={t('course.buyers.revokeTitle', { name: revoking?.centerName ?? '' })}
        text={t('course.buyers.revokeText')}
        submit={t('course.buyers.revoke')}
        busy={busy}
        onClose={() => setRevoking(null)}
        onSave={reason =>
          revokeAccess({ accessId: revoking!.id, reason })
            .unwrap()
            .then(() => toast.success(t('course.buyers.revoked', { name: revoking!.centerName })))
        }
      />
    </Panel>
  )
}
