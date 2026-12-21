/* Таблица реестра центров (PLT-CTR-010). От 1280 px — таблица, уже — карточки из тех же столбцов.
   В строке только главное; клик по строке открывает страницу центра, где собраны подробности и все действия. */
import { ChevronRight } from 'lucide-react'
import { useEffect } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { isShowingPrevious } from '@/api/query-state'
import { Pager } from '@/global/components/Pager'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import type { CenterDto } from '@/features/centers/api/types'
import { formatNumber } from '@/lib/format'
import { PAGE_SIZE, pageCount } from '@/lib/pager'
import { useGetCentersQuery } from './api/centersApi'
import { BalanceInfo, HealthInfo, NameInfo, PlanTag, StaffInfo } from './components/cells'
import type { useCentersFilters } from './use-centers-filters'

export function Table({ state }: { state: ReturnType<typeof useCentersFilters> }) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const { filters, setPage, reset } = state
  const { q, plan, city, filter, page } = filters
  const list = useGetCentersQuery({ q, plan, city, filter, page, pageSize: PAGE_SIZE })
  const data = list.data
  const refreshing = isShowingPrevious(list)

  // страница опустела (ссылка на 9-ю страницу, центр ушёл из выборки) — показать последнюю существующую
  const lastPage = data ? pageCount(data.total) : 1
  const pageGone = !!data && !refreshing && data.items.length === 0 && data.total > 0 && page > lastPage
  useEffect(() => {
    if (pageGone) setPage(lastPage, { replace: true })
  }, [pageGone, lastPage, setPage])

  const columns: Column<CenterDto>[] = [
    { key: 'name', header: t('centers.columns.name'), card: 'title', className: 'min-w-44 whitespace-normal!', cell: c => <NameInfo c={c} /> },
    { key: 'plan', header: t('centers.columns.plan'), cell: c => <PlanTag plan={c.plan} /> },
    { key: 'staff', header: t('centers.columns.staff'), cell: c => <StaffInfo c={c} /> },
    { key: 'balance', header: t('centers.columns.balance'), align: 'right', cell: c => <BalanceInfo c={c} /> },
    { key: 'health', header: t('centers.columns.health'), className: 'min-w-48 whitespace-normal!', cell: c => <HealthInfo c={c} /> },
    { key: 'open', header: '', card: 'hidden', className: 'w-10', cell: () => <ChevronRight className="ml-auto size-4 text-slate-300" aria-hidden /> },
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
          onRowClick={c => navigate(`/platform/centers/${c.id}`)}
          refreshing={refreshing}
          skeletonRows={6}
        />
      </div>
      {data && (
        <Pager page={page} total={data.total} note={t('centers.platformTotal', { value: formatNumber(data.platformTotal) })} onPage={n => setPage(n)} />
      )}
    </>
  )
}
