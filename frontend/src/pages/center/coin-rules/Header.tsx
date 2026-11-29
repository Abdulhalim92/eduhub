/* «Добавить правило»; у заблокированного центра — пояснение (BR-012). */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { RuleDialog } from './components/RuleDialog'
import { useCoinRules, type CoinRulesFilters } from './use-coin-rules-filters'

export function Header({ filters }: { filters: CoinRulesFilters }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const scopes = useCoinRules(filters).data?.scopes
  const [open, setOpen] = useState(false)
  if (!center || !scopes) return null
  if (center.status !== 'active') return <p className="max-w-xs rounded-xl border border-amber-200 bg-amber-50 px-3 py-2 text-[11px] text-amber-800">{t('coinRules.blockedNote')}</p>
  return (
    <>
      <Button size="lg" onClick={() => setOpen(true)}>
        <Plus aria-hidden />
        {t('coinRules.add')}
      </Button>
      <RuleDialog open={open} centerId={center.id} scopes={scopes} onClose={() => setOpen(false)} />
    </>
  )
}
