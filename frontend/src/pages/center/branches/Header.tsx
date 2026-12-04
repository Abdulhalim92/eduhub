/* «Добавить филиал» — у действующего центра, пока не исчерпан лимит филиалов тарифа (BR-018); иначе пояснение. */
import { Plus } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import type { BranchesResponse } from './api/types'

export function Header({ data, onAdd }: { data: BranchesResponse | undefined; onAdd: () => void }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  if (!center || !data) return null
  const note = center.status !== 'active' ? t('branches.blockedNote') : data.meta.used >= data.meta.limit ? t('branches.limitNote', { plan: data.meta.plan, limit: data.meta.limit }) : null
  if (note) return <p className="max-w-xs rounded-xl border border-amber-200 bg-amber-50 px-3 py-2 text-[11px] text-amber-800">{note}</p>
  return (
    <Button size="lg" onClick={onAdd}>
      <Plus aria-hidden />
      {t('branches.add')}
    </Button>
  )
}
