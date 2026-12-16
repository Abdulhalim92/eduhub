/* Филиалы со статусом публикации; нет филиалов — пояснение со ссылкой на раздел (CTR-DSH-010, критерий 4). */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import type { DashboardBranch } from '../api/types'

const TONE: Record<DashboardBranch['status'], BadgeTone> = { published: 'emerald', pending: 'amber', returned: 'amber', rejected: 'rose' }

export function Branches({ items }: { items: DashboardBranch[] }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  return (
    <Panel className="flex flex-col gap-3 p-5" aria-labelledby="branches-title">
      <h2 id="branches-title" className="text-sm font-bold text-heading">
        {t('dashboard.branches')}
      </h2>
      {items.length === 0 ? (
        <p className="text-xs text-slate-500">
          {t('dashboard.branchesEmpty')}{' '}
          <Link to={`/center/branches${search}`} className="font-semibold text-brand hover:underline">
            {t('dashboard.branchesLink')}
          </Link>
        </p>
      ) : (
        <ul className="flex flex-col gap-2.5">
          {items.map(b => (
            <li key={b.name + b.address} className="flex items-start justify-between gap-3 text-xs">
              <div className="min-w-0">
                <div className="font-semibold text-heading">{b.name}</div>
                <div className="text-[11px] text-slate-500">{b.address}</div>
              </div>
              <StatusBadge tone={TONE[b.status] ?? 'slate'}>{b.statusLabel}</StatusBadge>
            </li>
          ))}
        </ul>
      )}
    </Panel>
  )
}
