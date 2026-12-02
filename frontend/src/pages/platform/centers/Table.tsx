/* Таблица реестра центров (PLT-CTR-010). От 1280 px — таблица, уже — карточки из тех же столбцов.
   Главная кнопка строки — «Войти» (режим поддержки), в меню — финансы, пополнение, SMS, тариф, модули. */
import { useEffect } from 'react'
import { useTranslation } from 'react-i18next'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/components/Pager'
import { DataTable } from '@/components/table/DataTable'
import type { Column } from '@/components/table/types'
import type { CenterDto } from '@/features/centers/api/types'
import { compact, useCenterActions } from '@/features/centers/use-center-actions'
import { formatNumber } from '@/lib/format'
import { PAGE_SIZE, pageCount } from '@/lib/pager'
import { useGetCentersQuery } from './api/centersApi'
import { BalanceInfo, NameInfo, OverdraftInfo, PlanInfo, SmsInfo, StaffInfo, StatusInfo } from './components/cells'
import type { useCentersFilters } from './use-centers-filters'

export function Table({ state }: { state: ReturnType<typeof useCentersFilters> }) {
  const { t } = useTranslation()
  const { filters, setPage, reset } = state
  const { q, plan, city, filter, page } = filters
  const list = useGetCentersQuery({ q, plan, city, filter, page, pageSize: PAGE_SIZE })
  const data = list.data
  const refreshing = isShowingPrevious(list)
  const actions = useCenterActions()

  // страница опустела (ссылка на 9-ю страницу, центр ушёл из выборки) — показать последнюю существующую
  const lastPage = data ? pageCount(data.total) : 1
  const pageGone = !!data && !refreshing && data.items.length === 0 && data.total > 0 && page > lastPage
  useEffect(() => {
    if (pageGone) setPage(lastPage, { replace: true })
  }, [pageGone, lastPage, setPage])

  const columns: Column<CenterDto>[] = [
    { key: 'name', header: t('centers.columns.name'), card: 'title', className: 'min-w-36 whitespace-normal!', cell: c => <NameInfo c={c} /> },
    // «(бесплатно)» переносится на вторую строку — столбец не раздувает таблицу
    { key: 'plan', header: t('centers.columns.plan'), className: 'max-w-28 whitespace-normal!', cell: c => <PlanInfo c={c} /> },
    { key: 'staff', header: t('centers.columns.staff'), headerClassName: 'whitespace-normal!', cell: c => <StaffInfo c={c} /> },
    { key: 'sms', header: t('centers.columns.sms'), align: 'right', headerClassName: 'whitespace-normal!', cell: c => <SmsInfo c={c} /> },
    { key: 'balance', header: t('centers.columns.balance'), align: 'right', headerClassName: 'whitespace-normal!', cell: c => <BalanceInfo c={c} /> },
    { key: 'overdraft', header: t('centers.columns.overdraft'), className: 'max-w-40 whitespace-normal!', cell: c => <OverdraftInfo c={c} /> },
    { key: 'status', header: t('centers.columns.status'), className: 'max-w-32 whitespace-normal!', cell: c => <StatusInfo c={c} /> },
  ]

  return (
    <>
      <div className="flex-1">
        <DataTable
          // пока страница исправляется — загрузка, а не «Ничего не найдено»
          data={pageGone ? undefined : data?.items}
          columns={columns}
          rowKey={c => c.id}
          rowLabel={c => c.name}
          error={list.error}
          onRetry={list.refetch}
          empty={{ text: t('centers.empty'), onReset: reset }}
          primaryAction={actions.enterButton}
          actions={c => compact([actions.item.finance(c), actions.item.topUp(c), actions.item.sms(c), actions.item.planChange(c), actions.item.modules(c), actions.item.people(c), actions.item.status(c)])}
          refreshing={refreshing}
          skeletonRows={6}
          // ячейки плотнее общего стиля: 8 столбцов должны поместиться на ноутбуке 1280 px
          className="[&_td]:px-2.5 [&_th]:px-2.5"
        />
      </div>
      {data && (
        <Pager page={page} total={data.total} note={t('centers.platformTotal', { value: formatNumber(data.platformTotal) })} onPage={n => setPage(n)} />
      )}
      {actions.ui}
    </>
  )
}
