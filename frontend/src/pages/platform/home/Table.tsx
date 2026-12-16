/* «Активность центров» (PLT-DSH-010, критерий 2): последние события журнала аудита по центрам — время, кто, действие, центр.
   Строка ведёт в реестр, отфильтрованный по центру; в меню — реестр и финансы центра. */
import { ExternalLink, Wallet } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate } from 'react-router'
import { Panel } from '@/global/components/Panel'
import type { RowAction } from '@/global/components/RowActions'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { useFinanceUi } from '@/features/finance/use-finance-ui'
import { formatDateTime } from '@/lib/format'
import type { AuditEntry } from '@/pages/platform/audit/api/types'
import { actionLabel } from '@/pages/platform/audit/components/labels'
import { useGetCentersQuery } from '@/pages/platform/centers/api/centersApi'
import { useGetRecentActivityQuery } from './api/homeApi'

export function Table() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const finance = useFinanceUi()
  const { data, error, refetch } = useGetRecentActivityQuery(5)
  // у записей журнала, сделанных до заполнения entity.name сервером, имени нет — берём из реестра (до 100 центров)
  const needNames = !!data?.some(e => !e.entity.name)
  const centers = useGetCentersQuery({ page: 1, pageSize: 100 }, { skip: !needNames }).data?.items
  const centerId = (e: AuditEntry) => Number(e.entity.id) || 0
  const centerName = (e: AuditEntry) => e.entity.name || centers?.find(c => c.id === centerId(e))?.name || ''
  const registryUrl = (e: AuditEntry) => (centerName(e) ? `/platform/centers?q=${encodeURIComponent(centerName(e))}` : '/platform/centers')

  const columns: Column<AuditEntry>[] = [
    { key: 'at', header: t('home.activity.columns.at'), className: 'whitespace-nowrap text-slate-500 tabular-nums', cell: e => formatDateTime(e.at) },
    {
      key: 'action',
      header: t('home.activity.columns.action'),
      card: 'title',
      className: 'min-w-48 whitespace-normal!',
      cell: e => (
        <>
          <div className="font-semibold text-heading">{actionLabel(t, e.action)}</div>
          {e.reason && <div className="text-[11px] text-slate-400">{e.reason}</div>}
        </>
      ),
    },
    {
      key: 'center',
      header: t('home.activity.columns.center'),
      cell: e => (
        // ссылка — для клавиатуры и «открыть в новой вкладке»; клик по строке делает то же
        <Link to={registryUrl(e)} className="font-semibold text-heading hover:text-brand" onClick={ev => ev.stopPropagation()}>
          {centerName(e) || t('home.activity.center', { id: centerId(e) })}
        </Link>
      ),
    },
    {
      key: 'actor',
      header: t('home.activity.columns.actor'),
      cell: e => (
        <>
          <div className="text-heading">{e.actor.name}</div>
          <div className="text-[11px] text-slate-400">{e.actor.role}</div>
        </>
      ),
    },
  ]

  const actions = (e: AuditEntry): RowAction[] => [
    { label: t('home.activity.openInRegistry'), hint: t('home.activity.openInRegistryHint'), icon: ExternalLink, onSelect: () => navigate(registryUrl(e)) },
    ...(centerId(e) ? [{ label: t('finance.menu.finance'), icon: Wallet, onSelect: () => finance.openFinance(centerId(e)) }] : []),
  ]

  return (
    <Panel className="overflow-hidden" aria-labelledby="activity-title">
      <div className="flex flex-wrap items-center justify-between gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
        <div>
          <h2 id="activity-title" className="text-sm font-bold text-heading">
            {t('home.activity.title')}
          </h2>
          <p className="mt-0.5 text-[11px] text-slate-500">{t('home.activity.subtitle')}</p>
        </div>
        <Link to="/platform/centers" className="text-xs font-semibold whitespace-nowrap text-brand hover:underline">
          {t('home.activity.allCenters')}
        </Link>
      </div>
      <DataTable
        data={data}
        columns={columns}
        rowKey={e => e.id}
        rowLabel={e => `${formatDateTime(e.at)} · ${actionLabel(t, e.action)}`}
        error={error}
        onRetry={refetch}
        empty={{ text: t('home.activity.empty') }}
        actions={actions}
        onRowClick={e => navigate(registryUrl(e))}
        tableFrom="md"
      />
      {finance.ui}
    </Panel>
  )
}
