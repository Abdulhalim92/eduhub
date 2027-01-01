/* «Награды» ученика и родителя (CTR-CIN-020, BR-055): каталог центра — категория, «Хватает баллов», по 10 на странице;
   обмен с подтверждением; «Мои заказы» — статус выдачи и причина отмены. Вкладка, фильтры и страница — в адресе.
   Данные и обмен — параметрами: свой кабинет ученика или ребёнок родителя. Купить награду за деньги нельзя. */
import { Gift } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { FilterChip } from '@/global/components/filters'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { StatTile } from '@/global/components/StatTile'
import { StatusBadge } from '@/global/components/StatusBadge'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { useDates } from '@/lib/dates'
import { formatNumber } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import { categoriesOf, filterCatalog, filterOrders, ORDER_FILTERS, ORDER_TONE, shortOf, type OrderFilter } from './lib'
import { RedeemDialog, type Redeem } from './RedeemDialog'
import type { RewardCatalog, RewardItem, RewardOrder } from './types'

type Q<T> = { data?: T; error?: unknown; refetch: () => unknown }
const TABS = ['catalog', 'orders'] as const
type Tab = (typeof TABS)[number]

export function RewardsView({ catalog, orders, redeem }: { catalog: Q<RewardCatalog>; orders: Q<RewardOrder[]>; redeem: Redeem }) {
  const { t } = useTranslation()
  const filters = useUrlFilters({ tab: 'catalog', cat: '', can: '', show: 'all' }, { tab: TABS, can: ['1'], show: ORDER_FILTERS })
  const tab = filters.values.tab as Tab
  const pending = orders.data?.filter(o => o.status === 'pending').length

  return (
    <div className="flex flex-col gap-4">
      <div className="grid grid-cols-2 gap-3">
        <StatTile label={t('rewards.balance')} value={catalog.data ? formatNumber(catalog.data.balance) : '—'} sub={t('rewards.balanceSub')} />
        <StatTile label={t('rewards.pending')} value={pending === undefined ? '—' : formatNumber(pending)} sub={t('rewards.pendingSub')} />
      </div>
      <Segmented<Tab>
        label={t('rewards.sections')}
        value={tab}
        onChange={v => filters.set('tab', v)}
        options={[
          { value: 'catalog', label: t('rewards.catalog') },
          { value: 'orders', label: t('rewards.orders') },
        ]}
      />
      {tab === 'catalog' ? <Catalog q={catalog} filters={filters} redeem={redeem} /> : <Orders q={orders} filters={filters} />}
    </div>
  )
}

type Filters = ReturnType<typeof useUrlFilters<'tab' | 'cat' | 'can' | 'show'>>

function Catalog({ q, filters, redeem }: { q: Q<RewardCatalog>; filters: Filters; redeem: Redeem }) {
  const { t } = useTranslation()
  const [picked, setPicked] = useState<RewardItem | null>(null)
  const items = q.data?.items ?? []
  const balance = q.data?.balance ?? 0
  const cats = categoriesOf(items)
  const cat = cats.includes(filters.values.cat) ? filters.values.cat : ''
  const can = filters.values.can === '1'
  const view = paginate(filterCatalog(items, cat, can), filters.page, PAGE_SIZE)
  const filtered = cat !== '' || can

  return (
    <Panel className="flex min-h-64 flex-col overflow-hidden">
      <div className="flex flex-col gap-2 border-b border-slate-100 px-4 py-3 sm:px-6">
        <div role="group" aria-label={t('rewards.filter')} className="flex flex-wrap gap-2">
          <FilterChip active={cat === ''} onClick={() => filters.set('cat', '')}>
            {t('rewards.allCategories')}
          </FilterChip>
          {cats.map(c => (
            <FilterChip key={c} active={cat === c} onClick={() => filters.set('cat', c)}>
              {c}
            </FilterChip>
          ))}
          <FilterChip active={can} onClick={() => filters.set('can', can ? '' : '1')}>
            {t('rewards.affordable')}
          </FilterChip>
        </div>
        <p className="text-[11px] text-slate-500">{t('rewards.hint')}</p>
      </div>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton cards />
      ) : view.total === 0 ? (
        <ListEmpty text={filtered ? t('rewards.emptyFiltered') : t('rewards.empty')} onReset={filtered ? () => filters.reset(['cat', 'can']) : undefined} />
      ) : (
        <ul className="grid flex-1 gap-3 p-4 sm:grid-cols-2 sm:p-6">
          {view.items.map(r => (
            <li key={r.id} className="flex gap-3 rounded-2xl border border-slate-100 p-3">
              <RewardImage url={r.imageUrl} />
              <div className="flex min-w-0 flex-1 flex-col gap-1.5">
                {r.category && <span className="text-[11px] font-semibold text-slate-500">{r.category}</span>}
                <span className="text-sm font-bold text-heading">{r.name}</span>
                {r.description && <p className="line-clamp-2 text-xs text-slate-600">{r.description}</p>}
                <div className="flex flex-wrap items-center gap-x-3 gap-y-1 text-xs">
                  <span className="font-bold text-brand">{t('rewards.price', { count: r.price, n: formatNumber(r.price) })}</span>
                  {r.remaining !== null && <span className="text-slate-500">{t('rewards.remaining', { n: formatNumber(r.remaining) })}</span>}
                </div>
                {r.affordable ? (
                  <Button className="mt-1 self-start" onClick={() => setPicked(r)}>
                    {t('rewards.redeem')}
                  </Button>
                ) : (
                  <span className="mt-1 text-[11px] text-slate-500">{t('rewards.short', { count: shortOf(r, balance), n: formatNumber(shortOf(r, balance)) })}</span>
                )}
              </div>
            </li>
          ))}
        </ul>
      )}
      <Pager page={view.page} total={view.total} onPage={filters.setPage} />
      {picked && (
        <RedeemDialog
          item={picked}
          balance={balance}
          redeem={redeem}
          onClose={() => setPicked(null)}
          onDone={() => {
            setPicked(null)
            filters.set('tab', 'orders')
          }}
        />
      )}
    </Panel>
  )
}

/** Картинка награды; ссылка живёт 15 минут — при ошибке загрузки показываем значок. */
function RewardImage({ url }: { url: string | null }) {
  const [broken, setBroken] = useState(false)
  return (
    <div className="flex size-20 shrink-0 items-center justify-center overflow-hidden rounded-xl bg-slate-50">
      {url && !broken ? (
        <img src={url} alt="" loading="lazy" onError={() => setBroken(true)} className="size-full object-cover" />
      ) : (
        <Gift className="size-8 text-brand" aria-hidden />
      )}
    </div>
  )
}

function Orders({ q, filters }: { q: Q<RewardOrder[]>; filters: Filters }) {
  const { t } = useTranslation()
  const dates = useDates()
  const show = filters.values.show as OrderFilter
  const view = paginate(filterOrders(q.data ?? [], show), filters.page, PAGE_SIZE)

  return (
    <Panel className="flex min-h-64 flex-col overflow-hidden">
      <div role="group" aria-label={t('rewards.ordersFilter')} className="flex flex-wrap gap-2 border-b border-slate-100 px-4 py-3 sm:px-6">
        {ORDER_FILTERS.map(f => (
          <FilterChip key={f} active={show === f} onClick={() => filters.set('show', f)}>
            {t(`rewards.show.${f}`)}
          </FilterChip>
        ))}
      </div>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton cards />
      ) : view.total === 0 ? (
        <ListEmpty text={show !== 'all' ? t('rewards.ordersEmptyFiltered') : t('rewards.ordersEmpty')} onReset={show !== 'all' ? () => filters.set('show', 'all') : undefined} />
      ) : (
        <ul className="flex-1 divide-y divide-slate-100">
          {view.items.map(o => (
            <li key={o.id} className="flex flex-col gap-2 px-4 py-4 sm:px-6">
              <div className="flex flex-wrap items-start justify-between gap-2">
                <div className="min-w-0">
                  <div className="text-sm font-bold text-heading">{o.rewardName}</div>
                  <div className="text-[11px] text-slate-500">
                    {t('rewards.orderMeta', { count: o.points, n: formatNumber(o.points), date: dates.dateTime(o.createdAt) })}
                  </div>
                </div>
                <StatusBadge tone={ORDER_TONE[o.status] ?? 'slate'}>{t(`rewards.status.${o.status}`, { defaultValue: o.status })}</StatusBadge>
              </div>
              {o.status === 'pending' && <p className="text-xs text-slate-600">{t('rewards.pendingHint')}</p>}
              {o.status === 'issued' && o.issuedAt && <p className="text-xs text-slate-600">{t('rewards.issuedAt', { date: dates.dateTime(o.issuedAt) })}</p>}
              {o.status === 'cancelled' && (
                <p className="rounded-xl bg-slate-50 px-3 py-2 text-xs text-slate-600">
                  {o.cancelReason ? t('rewards.cancelReason', { reason: o.cancelReason, n: formatNumber(o.points) }) : t('rewards.cancelled', { n: formatNumber(o.points) })}
                </p>
              )}
            </li>
          ))}
        </ul>
      )}
      <Pager page={view.page} total={view.total} onPage={filters.setPage} />
    </Panel>
  )
}
