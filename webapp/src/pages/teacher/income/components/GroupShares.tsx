/* «По группам»: начисления месяца по группам с долей (CTR-PAY-010); нажатие на группу фильтрует список начислений. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { ProgressBar } from '@/global/components/ProgressBar'
import { formatMoney } from '@/lib/format'
import { cn } from '@/lib/utils'
import type { SalaryAccrual } from '../../api/types'
import { groupShares } from '../../lib/income'

type Props = { accruals: SalaryAccrual[]; selected: number; onSelect: (groupId: number) => void }

export function GroupShares({ accruals, selected, onSelect }: Props) {
  const { t } = useTranslation()
  const shares = groupShares(accruals)
  if (shares.length < 2) return null
  return (
    <Panel className="p-4 sm:p-5">
      <h2 className="text-sm font-bold text-heading">{t('teacher.income.byGroups')}</h2>
      <ul className="mt-3 flex flex-col gap-1">
        {shares.map(s => (
          <li key={s.groupId}>
            <button
              type="button"
              aria-pressed={selected === s.groupId}
              onClick={() => onSelect(selected === s.groupId ? 0 : s.groupId)}
              className={cn('w-full rounded-lg px-2 py-2 text-left transition hover:bg-slate-50', selected === s.groupId && 'bg-brand-subtle/60')}
            >
              <div className="flex items-baseline justify-between gap-2 text-xs">
                <span className="truncate font-semibold text-slate-700">{s.name}</span>
                <span className="font-semibold whitespace-nowrap text-heading tabular-nums">{formatMoney(s.total)}</span>
              </div>
              <ProgressBar pct={s.pct} className="mt-1.5" barClassName="bg-brand" />
              <div className="mt-1 text-[11px] text-slate-500">
                {t('teacher.income.lessons', { count: s.count })} · {s.pct}%
              </div>
            </button>
          </li>
        ))}
      </ul>
    </Panel>
  )
}
