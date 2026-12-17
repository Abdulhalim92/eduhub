/* «Скидки» (CTR-FIN-100, BR-037): правила скидок центра — процент или сумма, срок действия; архив вместо удаления.
   Назначают скидку ученику из «Пользователи» → «Скидки ученика». */
import { Archive, Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import { DataTable } from '@/global/components/table/DataTable'
import type { Column } from '@/global/components/table/types'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useArchiveDiscountRuleMutation, useGetDiscountRulesQuery } from '@/features/discounts/api/discountsApi'
import type { DiscountRule } from '@/features/discounts/api/types'
import { ruleUntil, ruleValue } from '@/features/discounts/rule-value'
import { RuleDialog } from './components/RuleDialog'

export function Discounts() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const centerId = center?.id ?? 0
  const query = useGetDiscountRulesQuery(centerId, { skip: !center })
  const [archive] = useArchiveDiscountRuleMutation()
  const [open, setOpen] = useState(false)
  const writable = center?.status === 'active'

  const doArchive = async (r: DiscountRule) => {
    try {
      await archive({ centerId, id: r.id }).unwrap()
      toast.success(t('discounts.archived', { name: r.name }))
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  const columns: Column<DiscountRule>[] = [
    { key: 'name', header: t('discounts.columns.name'), card: 'title', className: 'font-semibold text-heading', cell: r => r.name },
    { key: 'value', header: t('discounts.columns.value'), className: 'tabular-nums', cell: r => `${ruleValue(r)} · ${t(`discounts.kinds.${r.kind}`)}` },
    { key: 'until', header: t('discounts.columns.until'), className: 'text-slate-500', cell: r => ruleUntil(t, r) },
    { key: 'status', header: t('discounts.columns.status'), cell: r => <StatusBadge tone={r.status === 'active' ? 'emerald' : 'slate'}>{t(`discounts.status.${r.status}`)}</StatusBadge> },
  ]

  return (
    <Page
      title={t('discounts.title')}
      subtitle={t('discounts.subtitle')}
      actions={
        writable && (
          <Button size="lg" onClick={() => setOpen(true)}>
            <Plus aria-hidden />
            {t('discounts.add')}
          </Button>
        )
      }
    >
      <p className="rounded-xl border border-slate-200 bg-slate-50 px-4 py-3 text-[11px] leading-relaxed text-slate-600">{t('discounts.note')}</p>
      <Panel className="overflow-hidden">
        <DataTable
          data={query.data}
          columns={columns}
          rowKey={r => r.id}
          rowLabel={r => r.name}
          error={query.error}
          onRetry={query.refetch}
          empty={{ text: t('discounts.empty') }}
          actions={writable ? r => (r.status === 'active' ? [{ label: t('discounts.menu.archive'), hint: t('discounts.menu.archiveHint'), icon: Archive, onSelect: () => doArchive(r) }] : []) : undefined}
        />
      </Panel>
      {center && <RuleDialog open={open} centerId={centerId} onClose={() => setOpen(false)} />}
    </Page>
  )
}
