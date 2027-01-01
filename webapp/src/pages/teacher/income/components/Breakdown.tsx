/* «Из чего складывается»: начисления по схемам с долей, ручные записи центра (премия +, аванс и штраф −) и итог с сервера. */
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { ProgressBar } from '@/global/components/ProgressBar'
import { formatMoney, formatSignedMoney } from '@/lib/format'
import type { SalaryAccrual, SalaryEntry } from '../../api/types'
import { entrySign, schemeShares } from '../../lib/income'

export function Breakdown({ accruals, entries, net }: { accruals: SalaryAccrual[]; entries: SalaryEntry[]; net: number }) {
  const { t } = useTranslation()
  const shares = schemeShares(accruals)
  if (shares.length === 0 && entries.length === 0) return null
  return (
    <Panel className="p-4 sm:p-5">
      <h2 className="text-sm font-bold text-heading">{t('teacher.income.breakdown')}</h2>
      <ul className="mt-3 flex flex-col gap-3">
        {shares.map(s => (
          <li key={s.scheme}>
            <div className="flex items-baseline justify-between gap-2 text-xs">
              <span className="font-semibold text-slate-700">{t(`teacher.income.schemes.${s.scheme}`, { defaultValue: s.scheme })}</span>
              <span className="font-semibold whitespace-nowrap text-heading tabular-nums">{formatMoney(s.total)}</span>
            </div>
            <ProgressBar pct={s.pct} className="mt-1.5" barClassName="bg-brand" />
            <div className="mt-1 text-[11px] text-slate-500">
              {t('teacher.income.lessons', { count: s.count })} · {s.pct}%
            </div>
          </li>
        ))}
      </ul>
      {entries.length > 0 && (
        <ul className="mt-4 divide-y divide-slate-100 border-t border-slate-100">
          {entries.map(e => (
            <li key={e.id} className="flex items-start justify-between gap-3 py-2.5">
              <div className="min-w-0">
                <div className="text-xs font-semibold text-heading">{t(`teacher.income.entries.${e.kind}`)}</div>
                <div className="text-[11px] text-slate-500">{e.reason}</div>
              </div>
              <span className={entrySign(e) > 0 ? 'text-xs font-semibold text-emerald-700 tabular-nums' : 'text-xs font-semibold text-rose-700 tabular-nums'}>
                {formatSignedMoney(entrySign(e) * e.amount)}
              </span>
            </li>
          ))}
        </ul>
      )}
      <div className="mt-3 flex items-baseline justify-between border-t border-slate-200 pt-3 text-sm">
        <span className="font-semibold text-heading">{t('teacher.income.total')}</span>
        <span className="font-extrabold text-heading tabular-nums">{formatMoney(net)}</span>
      </div>
    </Panel>
  )
}
