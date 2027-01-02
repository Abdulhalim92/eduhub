/* Начисления за занятия месяца, новые сверху, по 10 на странице. Фильтры по группе и по схеме оплаты — если их больше одной
   (группу можно задать снаружи: «По группам»); у строки — группа, дата занятия и метка «Замена». Строка открывает расчётный лист
   начисления (оттуда — журнал занятия). compact — вложенный список в строке выплаты. */
import { ChevronRight } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { FilterChip } from '@/global/components/filters'
import { StatusBadge } from '@/global/components/StatusBadge'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { ListEmpty } from '@/global/components/list-states'
import { parseDay, useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import { cn } from '@/lib/utils'
import type { SalaryAccrual } from '../../api/types'
import { AccrualSheet } from './AccrualSheet'

type Props = { accruals: SalaryAccrual[]; compact?: boolean; group?: number; onGroup?: (groupId: number) => void }

export function AccrualsList({ accruals, compact = false, group: outerGroup, onGroup }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  const [page, setPage] = useState(1)
  const [scheme, setScheme] = useState('')
  const [innerGroup, setInnerGroup] = useState(0)
  const [open, setOpen] = useState<SalaryAccrual | null>(null)
  const group = outerGroup ?? innerGroup
  const schemes = [...new Set(accruals.map(a => a.schemeType))].sort()
  const groups = [...new Map(accruals.map(a => [a.groupId, a.groupName])).entries()].sort((a, b) => a[1].localeCompare(b[1]))
  const rows = accruals
    .filter(a => (!scheme || a.schemeType === scheme) && (!group || a.groupId === group))
    .sort((a, b) => b.at.localeCompare(a.at) || b.id - a.id)
  const schemeName = (s: string) => t(`teacher.income.schemes.${s}`, { defaultValue: s })
  const pick = (s: string) => {
    setScheme(s)
    setPage(1)
  }
  const pickGroup = (g: number) => {
    if (onGroup) onGroup(g)
    else setInnerGroup(g)
    setPage(1)
  }

  const list =
    accruals.length === 0 ? (
      <ListEmpty text={t('teacher.income.noAccruals')} />
    ) : (
      <>
        {groups.length > 1 && (
          <div role="group" aria-label={t('teacher.income.groupFilter')} className={cn('flex flex-wrap gap-2', compact ? 'px-4 pt-2' : 'px-4 pt-3 sm:px-5')}>
            <FilterChip active={!group} onClick={() => pickGroup(0)}>
              {t('teacher.income.allGroups')}
            </FilterChip>
            {groups.map(([id, name]) => (
              <FilterChip key={id} active={group === id} onClick={() => pickGroup(id)}>
                {name}
              </FilterChip>
            ))}
          </div>
        )}
        {schemes.length > 1 && (
          <div role="group" aria-label={t('teacher.income.schemeFilter')} className={cn('flex flex-wrap gap-2', compact ? 'px-4 pt-2' : 'px-4 pt-3 sm:px-5')}>
            <FilterChip active={!scheme} onClick={() => pick('')}>
              {t('teacher.income.allSchemes')}
            </FilterChip>
            {schemes.map(s => (
              <FilterChip key={s} active={scheme === s} onClick={() => pick(s)}>
                {schemeName(s)}
              </FilterChip>
            ))}
          </div>
        )}
        <ul className="mt-2 divide-y divide-slate-100">
          {rows.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(a => (
            <li key={a.id}>
              <button type="button" onClick={() => setOpen(a)} className={cn('flex w-full items-center gap-3 py-3 text-left transition hover:bg-slate-50', compact ? 'px-4' : 'px-4 sm:px-5')}>
                <div className="min-w-0 flex-1">
                  <div className="truncate text-sm font-semibold text-heading">{a.groupName || dates.date(a.at)}</div>
                  <div className="mt-0.5 truncate text-[11px] text-slate-500">
                    {[a.lessonDate ? dates.dayMonth(parseDay(a.lessonDate)) : dates.date(a.at), a.detail || schemeName(a.schemeType)].join(' · ')}
                  </div>
                </div>
                {a.substitution && <StatusBadge tone="amber">{t('teacher.income.substitution')}</StatusBadge>}
                <span className="text-sm font-semibold text-heading tabular-nums">{formatMoney(a.amount)}</span>
                <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
              </button>
            </li>
          ))}
        </ul>
        <Pager page={page} total={rows.length} onPage={setPage} />
        {open && <AccrualSheet accrual={open} onClose={() => setOpen(null)} />}
      </>
    )

  if (compact) return <div className="bg-slate-50/60">{list}</div>
  return (
    <Panel className="overflow-hidden">
      <h2 className="px-4 pt-4 text-sm font-bold text-heading sm:px-5">{t('teacher.income.accruals')}</h2>
      {list}
    </Panel>
  )
}
