/* Доход преподавателя (CTR-PAY-040, BR-054): вкладки «Месяц» (итог, статус выплаты, график, начисления), «Период»
   (квартал, год, диапазон), «Выплаты» (способ получения и история) и «Справки» (справка о доходе, PDF о выплатах).
   Месяц, период и вкладка — в адресе (?period=, ?kind=&from=&to=, ?tab=). */
import { useSearchParams } from 'react-router'
import { useTranslation } from 'react-i18next'
import { Segmented } from '@/global/components/Segmented'
import { dushanbePeriod, quarterOf, safePeriod, shiftPeriod, yearOf, type PeriodKind } from '../lib/income'
import { useNow } from '../lib/time'
import { DocsTab } from './components/DocsTab'
import { MonthTab } from './components/MonthTab'
import { PayoutsTab } from './components/PayoutsTab'
import { PeriodTab, type PeriodValue } from './components/PeriodTab'

const TABS = ['month', 'period', 'payouts', 'docs'] as const
const KINDS: PeriodKind[] = ['quarter', 'year', 'range']

/** Период из адреса: квартал и год — по первому месяцу (по умолчанию текущие), диапазон — как задан (по умолчанию 3 месяца). */
function periodFrom(params: URLSearchParams, current: string): PeriodValue {
  const kind = (KINDS as string[]).includes(params.get('kind') ?? '') ? (params.get('kind') as PeriodKind) : 'quarter'
  const from = params.get('from') || ''
  const anchor = safePeriod(from, current)
  if (kind === 'quarter') return { kind, ...quarterOf(anchor) }
  if (kind === 'year') return { kind, ...yearOf(anchor) }
  return { kind, from: from || shiftPeriod(current, -2), to: params.get('to') || current }
}
type Tab = (typeof TABS)[number]

export function Income() {
  const { t } = useTranslation()
  const [params, setParams] = useSearchParams()
  const current = dushanbePeriod(useNow(60_000))
  const period = safePeriod(params.get('period'), current)
  const tab: Tab = (TABS as readonly string[]).includes(params.get('tab') ?? '') ? (params.get('tab') as Tab) : 'month'
  const pv = periodFrom(params, current)
  // пустое значение убирает ключ из адреса (смена вида периода сбрасывает from и to)
  const patch = (next: Record<string, string>) =>
    setParams(
      p => {
        const q = new URLSearchParams(p)
        for (const [k, v] of Object.entries(next)) {
          if (v) q.set(k, v)
          else q.delete(k)
        }
        return q
      },
      { replace: true },
    )

  return (
    <div className="flex flex-col gap-4">
      <Segmented
        label={t('teacher.income.tabsLabel')}
        value={tab}
        options={TABS.map(v => ({ value: v, label: t(`teacher.income.tabs.${v}`) }))}
        onChange={v => patch({ tab: v })}
      />
      {tab === 'month' && <MonthTab key={period} period={period} current={current} onPeriod={p => patch({ period: p })} />}
      {tab === 'period' && (
        <PeriodTab value={pv} current={current} onChange={v => patch({ kind: v.kind, from: v.from, to: v.to })} onMonth={p => patch({ tab: 'month', period: p })} />
      )}
      {tab === 'payouts' && <PayoutsTab />}
      {tab === 'docs' && <DocsTab current={current} />}
    </div>
  )
}
