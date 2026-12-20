/* «Все центры» (PLT-CTR-010): реестр учебных центров — фильтры в одну строку, таблица с главным, страницы.
   Подробности и действия с центром — на его странице (/platform/centers/:id). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { PAGE_SIZE } from '@/lib/pager'
import { useGetCentersQuery } from './api/centersApi'
import { Filters } from './Filters'
import { Header } from './Header'
import { Table } from './Table'
import { useCentersFilters } from './use-centers-filters'

export function Centers() {
  const { t } = useTranslation()
  const filters = useCentersFilters()
  const { q, plan, city, filter, page } = filters.filters
  // тот же запрос, что у таблицы: сводка в подзаголовке
  const data = useGetCentersQuery({ q, plan, city, filter, page, pageSize: PAGE_SIZE }).data
  const subtitle = data
    ? `${t('centers.summary.total', { count: data.platformTotal })} · ${t('centers.summary.subscriptions', { count: data.tiles.activeSubs })}`
    : t('centers.subtitle')
  return (
    <Page title={t('centers.title')} subtitle={subtitle} actions={<Header />}>
      <Panel className="flex min-h-120 flex-col overflow-hidden">
        <Filters state={filters} />
        <Table state={filters} />
      </Panel>
    </Page>
  )
}
