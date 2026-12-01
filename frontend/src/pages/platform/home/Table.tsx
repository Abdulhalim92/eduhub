/* «Активность центров» (PLT-DSH-010, критерий 2): последние активные центры. Строка ведёт в реестр, отфильтрованный по центру.
   В меню — реестр, вход в кабинет (режим поддержки), финансы центра. */
import { ExternalLink, LogIn, Wallet } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate } from 'react-router'
import { Panel } from '@/components/Panel'
import type { RowAction } from '@/components/RowActions'
import { DataTable } from '@/components/table/DataTable'
import type { Column } from '@/components/table/types'
import type { CenterDto } from '@/features/centers/api/types'
import { CenterStatusBadge } from '@/features/centers/CenterStatusBadge'
import { useLoginLabel } from '@/features/centers/use-login-label'
import { useFinanceUi } from '@/features/finance/use-finance-ui'
import { useEnterSupportNav } from '@/features/support/use-enter-support'
import { formatMoney } from '@/lib/format'
import { useGetRecentActivityQuery } from './api/homeApi'

const registryUrl = (c: CenterDto) => `/platform/centers?q=${encodeURIComponent(c.name)}`

export function Table() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const loginLabel = useLoginLabel()
  const finance = useFinanceUi()
  const support = useEnterSupportNav()
  const { data, error, refetch } = useGetRecentActivityQuery(5)

  const columns: Column<CenterDto>[] = [
    {
      key: 'name',
      header: t('home.activity.columns.center'),
      card: 'title',
      cell: c => (
        <>
          {/* ссылка — для клавиатуры и «открыть в новой вкладке»; клик по строке делает то же */}
          <Link to={registryUrl(c)} className="font-semibold text-heading hover:text-brand" onClick={e => e.stopPropagation()}>
            {c.name}
          </Link>
          <div className="text-[11px] text-slate-400">{c.city}</div>
        </>
      ),
    },
    { key: 'plan', header: t('home.activity.columns.plan'), cell: c => c.plan },
    { key: 'login', header: t('home.activity.columns.lastLogin'), cell: c => loginLabel(c) },
    { key: 'lessons', header: t('home.activity.columns.lessons'), align: 'right', cell: c => t('center.lessons', { count: c.lessons7d }) },
    { key: 'status', header: t('home.activity.columns.status'), cell: c => <CenterStatusBadge center={c} /> },
  ]

  const actions = (c: CenterDto): RowAction[] => [
    { label: t('home.activity.openInRegistry'), hint: t('home.activity.openInRegistryHint'), icon: ExternalLink, onSelect: () => navigate(registryUrl(c)) },
    ...(c.status === 'blocked' ? [] : [{ label: t('support.enterFull'), hint: t('support.enterMenuHint'), icon: LogIn, onSelect: () => support.enter(c) }]),
    {
      label: t('finance.menu.finance'),
      hint: t('finance.menu.financeHintShort', { balance: formatMoney(c.balance) }),
      icon: Wallet,
      onSelect: () => finance.openFinance(c.id),
    },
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
        rowKey={c => c.id}
        rowLabel={c => c.name}
        error={error}
        onRetry={refetch}
        actions={actions}
        onRowClick={c => navigate(registryUrl(c))}
        tableFrom="md"
      />
      {finance.ui}
      {support.ui}
    </Panel>
  )
}
