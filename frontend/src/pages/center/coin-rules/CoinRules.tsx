/* «Автоправила баллов» (CTR-CIN-010): условия, при которых ученик получает баллы. Баллы начисляют только автоправила
   и преподаватели, вручную администратор их не начисляет (BR-030). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { Header } from './Header'
import { Table } from './Table'
import { useCoinRulesFilters } from './use-coin-rules-filters'

export function CoinRules() {
  const { t } = useTranslation()
  const filters = useCoinRulesFilters()
  return (
    <Page title={t('coinRules.title')} subtitle={t('coinRules.subtitle')} actions={<Header filters={filters} />}>
      <p className="rounded-xl border border-slate-200 bg-slate-50 px-4 py-3 text-[11px] leading-relaxed text-slate-600">{t('coinRules.note')}</p>
      <Panel className="flex min-h-80 flex-col overflow-hidden">
        <Table filters={filters} />
      </Panel>
    </Page>
  )
}
