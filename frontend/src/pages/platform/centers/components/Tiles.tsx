import { useTranslation } from 'react-i18next'
import { useGetCentersQuery } from '../api/centersApi'
import type { useCentersFilters } from '../use-centers-filters'
import { StatTile } from '@/global/components/StatTile'
import { formatNumber } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'

/** Плитки реестра (PLT-CTR-010): всего на платформе, активные подписки, новые за месяц, баланс в минусе.
    Тот же запрос, что у таблицы (те же параметры) — RTK Query отправляет его один раз. */
export function Tiles({ state }: { state: ReturnType<typeof useCentersFilters> }) {
  const { t } = useTranslation()
  const { q, plan, city, filter, page } = state.filters
  const { data } = useGetCentersQuery({ q, plan, city, filter, page, pageSize: PAGE_SIZE })
  const v = (n: number | undefined) => (n === undefined ? '—' : formatNumber(n))
  const overdraft = data?.tiles.overdraft
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 xl:grid-cols-4">
      <StatTile label={t('centers.tiles.total')} value={v(data?.platformTotal)} sub={t('centers.tiles.totalSub')} />
      <StatTile label={t('centers.tiles.subscriptions')} value={v(data?.tiles.activeSubs)} sub={t('centers.tiles.subscriptionsSub')} />
      <StatTile
        label={t('centers.tiles.newMonth')}
        value={data ? t('centers.tiles.newMonthValue', { count: data.tiles.newMonth }) : '—'}
        sub={t('centers.tiles.newMonthSub')}
        valueClassName="text-emerald-600"
      />
      <StatTile
        label={t('centers.tiles.overdraft')}
        value={v(overdraft)}
        sub={overdraft ? t('centers.tiles.overdraftSub') : t('centers.tiles.overdraftNone')}
        valueClassName={overdraft === undefined ? undefined : overdraft ? 'text-rose-600' : 'text-emerald-600'}
      />
    </div>
  )
}
