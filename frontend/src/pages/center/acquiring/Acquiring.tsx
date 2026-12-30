/* «Эквайринг» (CTR-FIN-060, INT-ACQ-010): подключения платёжного шлюза для онлайн-оплаты учениками без участия сотрудника
   и поступления, которые шлюз прислал, но сервер не сопоставил с учеником. Реальный провайдер — после выбора (Q-006). */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatDateTime, formatMoney } from '@/lib/format'
import { useCreateConnectionMutation, useGetConnectionsQuery, useGetUnmatchedQuery } from './api/acquiringApi'
import type { Connection, Unmatched } from './api/types'
import { SecretDialog } from './components/SecretDialog'
import { webhookUrl } from './webhook-url'

export function Acquiring() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const centerId = center?.id ?? 0
  const connections = useGetConnectionsQuery(centerId, { skip: !center })
  const unmatched = useGetUnmatchedQuery(centerId, { skip: !center })
  const [create, creating] = useCreateConnectionMutation()
  const [created, setCreated] = useState<Connection | null>(null)

  const add = async () => {
    try {
      setCreated(await create(centerId).unwrap())
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  const connColumns: Column<Connection>[] = [
    { key: 'provider', header: t('acquiring.columns.provider'), card: 'title', className: 'font-semibold text-heading', cell: c => c.provider },
    { key: 'webhook', header: t('acquiring.columns.webhook'), className: 'max-w-96 whitespace-normal! font-mono text-[11px] break-all text-slate-600', cell: c => webhookUrl(c.token) },
    { key: 'status', header: t('acquiring.columns.status'), cell: c => <StatusBadge tone={c.active ? 'emerald' : 'slate'}>{c.active ? t('acquiring.active') : t('acquiring.inactive')}</StatusBadge> },
  ]
  const unColumns: Column<Unmatched>[] = [
    { key: 'at', header: t('acquiring.columns.at'), className: 'whitespace-nowrap text-slate-500', cell: u => formatDateTime(u.createdAt) },
    { key: 'ref', header: t('acquiring.columns.ref'), card: 'title', className: 'font-semibold text-heading', cell: u => u.studentRef || '—' },
    { key: 'amount', header: t('acquiring.columns.amount'), align: 'right', cell: u => <span className="font-bold tabular-nums">{formatMoney(u.amount)}</span> },
    { key: 'event', header: t('acquiring.columns.event'), className: 'font-mono text-[11px] text-slate-500', cell: u => u.eventId },
    { key: 'status', header: t('acquiring.columns.status'), cell: u => <StatusBadge tone={u.resolved ? 'emerald' : 'amber'}>{u.resolved ? t('acquiring.resolved') : t('acquiring.unresolved')}</StatusBadge> },
  ]

  return (
    <Page
      title={t('acquiring.title')}
      subtitle={t('acquiring.subtitle')}
      actions={
        center?.status === 'active' && (
          <Button size="lg" onClick={add} disabled={creating.isLoading}>
            <Plus aria-hidden />
            {t('acquiring.add')}
          </Button>
        )
      }
    >
      <Panel className="overflow-hidden" aria-labelledby="acq-conn">
        <h2 id="acq-conn" className="border-b border-slate-100 px-4 py-4 text-sm font-bold text-heading sm:px-6">
          {t('acquiring.connections')}
        </h2>
        <DataTable data={connections.data} columns={connColumns} rowKey={c => c.id} rowLabel={c => c.provider} error={connections.error} onRetry={connections.refetch} empty={{ text: t('acquiring.noConnections') }} />
      </Panel>
      <Panel className="overflow-hidden" aria-labelledby="acq-unmatched">
        <div className="border-b border-slate-100 px-4 py-4 sm:px-6">
          <h2 id="acq-unmatched" className="text-sm font-bold text-heading">
            {t('acquiring.unmatched')}
          </h2>
          <p className="mt-0.5 text-[11px] text-slate-500">{t('acquiring.unmatchedHint')}</p>
        </div>
        <DataTable data={unmatched.data} columns={unColumns} rowKey={u => u.id} rowLabel={u => u.eventId} error={unmatched.error} onRetry={unmatched.refetch} empty={{ text: t('acquiring.noUnmatched') }} />
      </Panel>
      <SecretDialog connection={created} onClose={() => setCreated(null)} />
    </Page>
  )
}
