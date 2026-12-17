/* Таблица «Риска оттока» (PLT-DSH-020): причины, последний вход, уроки, уровень риска, менеджер.
   Главная кнопка — «Связались» (у центра с контактом всегда есть менеджер — правило в api). */
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { Button } from '@/components/ui/button'
import type { CenterDto } from '@/features/centers/api/types'
import { compact, useCenterActions } from '@/features/centers/use-center-actions'
import { useGetDictionariesQuery } from '@/features/dictionaries/api/dictionariesApi'
import { useMarkCenterContactedMutation, useSetCenterManagerMutation } from './api/churnApi'
import { CenterInfo, LastLogin, ManagerSelect, RiskInfo } from './components/cells'
import { useChurnList, type ChurnFilters } from './use-churn-filters'

export function Table({ filters: f }: { filters: ChurnFilters }) {
  const { t } = useTranslation()
  const { query, page } = useChurnList(f)
  const data = query.data
  const managers = useGetDictionariesQuery().data?.managers ?? []
  const actions = useCenterActions()
  const [setCenterManager, managerState] = useSetCenterManagerMutation()
  const [markCenterContacted, contact] = useMarkCenterContactedMutation()
  const contactingId = contact.isLoading ? contact.originalArgs : undefined
  const fail = (e: unknown) => toast.error(errorMessage(e, t('common.saveError')))

  const changeManager = (c: CenterDto, manager: string | null) =>
    setCenterManager({ centerId: c.id, manager })
      .unwrap()
      .then(() => toast.success(manager ? t('churn.managerSet', { manager, name: c.name }) : t('churn.managerCleared', { name: c.name })), fail)
  const markContacted = (c: CenterDto) =>
    markCenterContacted(c.id)
      .unwrap()
      .then(() => toast.success(t('churn.contactedToast', { name: c.name })), fail)

  const columns: Column<CenterDto>[] = [
    { key: 'center', header: t('churn.columns.center'), card: 'title', className: 'min-w-56 whitespace-normal!', cell: c => <CenterInfo c={c} /> },
    { key: 'login', header: t('churn.columns.lastLogin'), cell: c => <LastLogin c={c} /> },
    { key: 'lessons', header: t('churn.columns.lessons'), align: 'right', headerClassName: 'whitespace-normal!', cell: c => <span className="tabular-nums">{c.lessons7d}</span> },
    { key: 'risk', header: t('churn.columns.risk'), cell: c => <RiskInfo c={c} /> },
    {
      key: 'manager',
      header: t('churn.columns.manager'),
      className: 'w-48',
      cell: c => (
        <ManagerSelect
          c={c}
          managers={managers}
          disabled={managerState.isLoading && managerState.originalArgs?.centerId === c.id}
          onChange={m => changeManager(c, m)}
        />
      ),
    },
  ]

  const primary = (c: CenterDto) =>
    c.contacted ? (
      <Button size="sm" variant="outline" disabled>
        {t('churn.contactedDone')}
      </Button>
    ) : (
      <Button size="sm" onClick={() => markContacted(c)} disabled={contactingId === c.id}>
        {t('churn.markContacted')}
      </Button>
    )

  return (
    <>
      <div className="flex-1">
        <DataTable
          data={data ? page.items : undefined}
          columns={columns}
          rowKey={c => c.id}
          rowLabel={c => c.name}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: t('churn.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
          primaryAction={primary}
          actions={c => compact([actions.item.enter(c), actions.item.modules(c), actions.item.finance(c), actions.item.planChange(c)])}
          refreshing={isShowingPrevious(query)}
        />
      </div>
      {data && page.total > 0 && (
        <Pager
          page={page.page}
          total={page.total}
          note={f.values.risk !== 'all' ? t('churn.totalByChip', { count: data.items.length }) : undefined}
          onPage={f.setPage}
        />
      )}
      {actions.ui}
    </>
  )
}
