/* Начисления за занятия месяца, новые сверху, по 10 на странице; строка с занятием открывает его журнал. */
import { ChevronRight } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { ListEmpty } from '@/global/components/list-states'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { PAGE_SIZE } from '@/lib/pager'
import type { SalaryAccrual } from '../../api/types'

export function AccrualsList({ accruals }: { accruals: SalaryAccrual[] }) {
  const { t } = useTranslation()
  const dates = useDates()
  const [page, setPage] = useState(1)
  const rows = [...accruals].sort((a, b) => b.at.localeCompare(a.at) || b.id - a.id)

  return (
    <Panel className="overflow-hidden">
      <h2 className="px-4 pt-4 text-sm font-bold text-heading sm:px-5">{t('teacher.income.accruals')}</h2>
      {rows.length === 0 ? (
        <ListEmpty text={t('teacher.income.noAccruals')} />
      ) : (
        <>
          <ul className="mt-2 divide-y divide-slate-100">
            {rows.slice((page - 1) * PAGE_SIZE, page * PAGE_SIZE).map(a => {
              const body = (
                <>
                  <div className="min-w-0 flex-1">
                    <div className="text-sm font-semibold text-heading">{dates.date(a.at)}</div>
                    <div className="mt-0.5 text-[11px] text-slate-500">{a.detail || t(`teacher.income.schemes.${a.schemeType}`, { defaultValue: a.schemeType })}</div>
                  </div>
                  <span className="text-sm font-semibold text-heading tabular-nums">{formatMoney(a.amount)}</span>
                </>
              )
              return (
                <li key={a.id}>
                  {a.lessonId ? (
                    <Link to={`/teacher/lessons/${a.lessonId}`} className="flex items-center gap-3 px-4 py-3 transition hover:bg-slate-50 sm:px-5">
                      {body}
                      <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                    </Link>
                  ) : (
                    <div className="flex items-center gap-3 px-4 py-3 sm:px-5">{body}</div>
                  )}
                </li>
              )
            })}
          </ul>
          <Pager page={page} total={rows.length} onPage={setPage} />
        </>
      )}
    </Panel>
  )
}
