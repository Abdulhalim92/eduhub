/* «Отзывы (NPS)»: ежемесячные оценки учеников и родителей и оценки после пробного урока; оценка ≤ 3 — тревожный сигнал. */
import { useTranslation } from 'react-i18next'
import { isShowingPrevious } from '@/api/query-state'
import { FilterChip, FilterSelect } from '@/components/filters'
import { Page } from '@/components/Page'
import { Pager } from '@/components/Pager'
import { Panel } from '@/components/Panel'
import { StatusBadge } from '@/components/StatusBadge'
import { DataTable } from '@/components/table/DataTable'
import type { Column } from '@/components/table/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useNames } from '@/features/cabinet/use-names'
import { formatDateTime } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import { periodLabel } from '@/lib/period'
import { useUrlFilters } from '@/lib/use-url-filters'
import { useGetNpsQuery } from './api/npsApi'
import type { NpsResponse } from './api/types'
import { Summary } from './components/Summary'

export function Nps() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const names = useNames()
  const f = useUrlFilters({ kind: '', period: '', alertOnly: '' }, { kind: ['', 'monthly', 'trial'], alertOnly: ['', 'true'] })
  const query = useGetNpsQuery({ centerId: center?.id ?? 0, ...f.values, page: f.page, pageSize: PAGE_SIZE }, { skip: !center })
  const data = query.data

  const columns: Column<NpsResponse>[] = [
    { key: 'at', header: t('nps.columns.at'), className: 'whitespace-nowrap text-slate-500', cell: r => formatDateTime(r.createdAt) },
    { key: 'student', header: t('nps.columns.student'), card: 'title', className: 'font-semibold text-heading', cell: r => r.student || names.student(r.studentId) },
    {
      key: 'stars',
      header: t('nps.columns.stars'),
      cell: r => (
        <span className="inline-flex items-center gap-2" aria-label={t('nps.stars', { count: r.stars })}>
          <span className={r.alert ? 'text-amber-600' : 'text-brand'} aria-hidden>
            {'★'.repeat(r.stars)}
            <span className="text-slate-200">{'★'.repeat(5 - r.stars)}</span>
          </span>
          {r.alert && <StatusBadge tone="rose">{t('nps.alert')}</StatusBadge>}
        </span>
      ),
    },
    { key: 'kind', header: t('nps.columns.kind'), cell: r => (r.kind === 'trial' ? t('nps.kinds.trial') : t('nps.kinds.monthlyOf', { period: r.period ? periodLabel(r.period) : '' })) },
    { key: 'comment', header: t('nps.columns.comment'), className: 'min-w-56 whitespace-normal! text-slate-600', cell: r => r.comment || '—' },
  ]

  return (
    <Page title={t('nps.title')} subtitle={t('nps.subtitle')}>
      {data ? <Summary s={data.summary} /> : <div className="h-28 animate-pulse rounded-2xl bg-slate-100" aria-busy />}
      <Panel className="flex min-h-80 flex-col overflow-hidden">
        <div className="flex flex-wrap items-center gap-3 border-b border-slate-100 px-4 py-4 sm:px-6">
          <FilterSelect label={t('nps.columns.kind')} value={f.values.kind} onChange={v => f.set('kind', v)}>
            <option value="">{t('nps.kinds.all')}</option>
            <option value="monthly">{t('nps.kinds.monthly')}</option>
            <option value="trial">{t('nps.kinds.trial')}</option>
          </FilterSelect>
          <label className="flex items-center gap-2 text-xs text-slate-500">
            {t('charges.fields.period')}
            <input type="month" value={f.values.period} onChange={e => f.set('period', e.target.value)} className="rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-xs" />
          </label>
          <FilterChip active={f.values.alertOnly === 'true'} onClick={() => f.set('alertOnly', f.values.alertOnly ? '' : 'true')}>
            {t('nps.alertOnly')}
          </FilterChip>
          {f.isFiltered() && (
            <button type="button" onClick={() => f.reset()} className="text-xs font-semibold text-brand hover:underline">
              {t('common.resetFilters')}
            </button>
          )}
        </div>
        <div className="flex-1">
          <DataTable
            data={data?.items}
            columns={columns}
            rowKey={r => r.id}
            rowLabel={r => `${r.student || names.student(r.studentId)} · ${formatDateTime(r.createdAt)}`}
            error={query.error}
            onRetry={query.refetch}
            empty={{ text: f.isFiltered() ? t('nps.emptyFiltered') : t('nps.empty'), onReset: f.isFiltered() ? () => f.reset() : undefined }}
            refreshing={isShowingPrevious(query)}
          />
        </div>
        {data && data.total > 0 && <Pager page={f.page} total={data.total} onPage={f.setPage} />}
      </Panel>
    </Page>
  )
}
