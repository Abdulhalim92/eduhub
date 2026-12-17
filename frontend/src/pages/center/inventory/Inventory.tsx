/* «Инвентарь» (CTR-AST-010): реестр активов центра, выдача ученику или сотруднику и контроль возврата.
   Модуль включается тарифом — без него сервер отвечает «Модуль инвентаря не подключён тарифом». */
import { HandHelping, Plus, Undo2 } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { FilterChip } from '@/global/components/filters'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useNames } from '@/features/cabinet/use-names'
import { formatDateTime } from '@/lib/format'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { useGetAssetsQuery, useGetOutstandingQuery, useReturnAssetMutation } from './api/inventoryApi'
import type { Asset, AssetIssue } from './api/types'
import { InventoryDialogs, type InventoryDialog } from './components/InventoryDialogs'

const TABS = ['assets', 'issued'] as const

export function Inventory() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const names = useNames()
  const centerId = center?.id ?? 0
  const f = useUrlFilters({ tab: 'assets' }, { tab: TABS })
  const tab = f.values.tab as (typeof TABS)[number]
  const assets = useGetAssetsQuery(centerId, { skip: !center })
  const issues = useGetOutstandingQuery(centerId, { skip: !center })
  const [giveBack] = useReturnAssetMutation()
  const [dialog, setDialog] = useState<InventoryDialog | null>(null)
  const writable = center?.status === 'active'
  const assetName = Object.fromEntries((assets.data ?? []).map(a => [a.id, a.name]))
  const holder = (i: AssetIssue) => (i.holderKind === 'student' ? names.student(i.holderId) : names.staff(i.holderId))

  const doReturn = async (i: AssetIssue) => {
    try {
      await giveBack({ centerId, issueId: i.id }).unwrap()
      toast.success(t('inventory.returned', { name: assetName[i.assetId] ?? '' }))
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  const assetColumns: Column<Asset>[] = [
    { key: 'name', header: t('inventory.columns.name'), card: 'title', className: 'font-semibold text-heading', cell: a => a.name },
    { key: 'category', header: t('inventory.columns.category'), className: 'text-slate-600', cell: a => a.category },
    { key: 'status', header: t('inventory.columns.status'), cell: a => <StatusBadge tone={a.status === 'available' ? 'emerald' : 'amber'}>{t(`inventory.status.${a.status}`)}</StatusBadge> },
  ]
  const issueColumns: Column<AssetIssue>[] = [
    { key: 'asset', header: t('inventory.columns.name'), card: 'title', className: 'font-semibold text-heading', cell: i => assetName[i.assetId] ?? t('inventory.assetNo', { id: i.assetId }) },
    {
      key: 'holder',
      header: t('inventory.columns.holder'),
      cell: i => (
        <>
          <div className="text-heading">{holder(i)}</div>
          <div className="text-[11px] text-slate-400">{t(`inventory.holders.${i.holderKind}`)}</div>
        </>
      ),
    },
    { key: 'at', header: t('inventory.columns.issuedAt'), className: 'whitespace-nowrap text-slate-500', cell: i => formatDateTime(i.issuedAt) },
    { key: 'note', header: t('inventory.columns.note'), className: 'text-slate-600', cell: i => i.note || '—' },
  ]

  return (
    <Page
      title={t('inventory.title')}
      subtitle={t('inventory.subtitle')}
      actions={
        writable && (
          <Button size="lg" onClick={() => setDialog({ kind: 'create' })}>
            <Plus aria-hidden />
            {t('inventory.add')}
          </Button>
        )
      }
    >
      <div className="flex flex-wrap gap-2" role="group" aria-label={t('inventory.tabs.label')}>
        {TABS.map(x => (
          <FilterChip key={x} active={tab === x} onClick={() => f.set('tab', x)}>
            {x === 'issued' && issues.data ? t('inventory.tabs.issuedCount', { count: issues.data.length }) : t(`inventory.tabs.${x}`)}
          </FilterChip>
        ))}
      </div>
      <Panel className="overflow-hidden">
        {tab === 'assets' ? (
          <DataTable
            data={assets.data}
            columns={assetColumns}
            rowKey={a => a.id}
            rowLabel={a => a.name}
            error={assets.error}
            onRetry={assets.refetch}
            empty={{ text: t('inventory.empty') }}
            actions={writable ? a => (a.status === 'available' ? [{ label: t('inventory.menu.issue'), icon: HandHelping, onSelect: () => setDialog({ kind: 'issue', asset: a }) }] : []) : undefined}
          />
        ) : (
          <DataTable
            data={issues.data}
            columns={issueColumns}
            rowKey={i => i.id}
            rowLabel={i => assetName[i.assetId] ?? String(i.assetId)}
            error={issues.error}
            onRetry={issues.refetch}
            empty={{ text: t('inventory.noIssued') }}
            actions={writable ? i => [{ label: t('inventory.menu.return'), icon: Undo2, onSelect: () => doReturn(i) }] : undefined}
          />
        )}
      </Panel>
      {center && <InventoryDialogs dialog={dialog} centerId={centerId} onClose={() => setDialog(null)} />}
    </Page>
  )
}
