/* Доход преподавателя (CTR-PAY-040, BR-054): вкладки «Месяц» (итог, статус выплаты, график, начисления), «Выплаты»
   (способ получения и история) и «Справки» (справка о доходе, PDF о выплатах). Месяц и вкладка — в адресе (?period=, ?tab=). */
import { useSearchParams } from 'react-router'
import { useTranslation } from 'react-i18next'
import { Segmented } from '@/global/components/Segmented'
import { dushanbePeriod, safePeriod } from '../lib/income'
import { useNow } from '../lib/time'
import { DocsTab } from './components/DocsTab'
import { MonthTab } from './components/MonthTab'
import { PayoutsTab } from './components/PayoutsTab'

const TABS = ['month', 'payouts', 'docs'] as const
type Tab = (typeof TABS)[number]

export function Income() {
  const { t } = useTranslation()
  const [params, setParams] = useSearchParams()
  const current = dushanbePeriod(useNow(60_000))
  const period = safePeriod(params.get('period'), current)
  const tab: Tab = (TABS as readonly string[]).includes(params.get('tab') ?? '') ? (params.get('tab') as Tab) : 'month'
  const patch = (next: Record<string, string>) => setParams(p => ({ ...Object.fromEntries(p), ...next }), { replace: true })

  return (
    <div className="flex flex-col gap-4">
      <Segmented
        label={t('teacher.income.tabsLabel')}
        value={tab}
        options={TABS.map(v => ({ value: v, label: t(`teacher.income.tabs.${v}`) }))}
        onChange={v => patch({ tab: v })}
      />
      {tab === 'month' && <MonthTab period={period} current={current} onPeriod={p => patch({ period: p })} />}
      {tab === 'payouts' && <PayoutsTab />}
      {tab === 'docs' && <DocsTab current={current} />}
    </div>
  )
}
