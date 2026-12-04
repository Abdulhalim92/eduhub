/* Действия кассы: настройки, смена (открыть / закрыть) и «Принять оплату». У заблокированного центра — пояснение (BR-012). */
import { Plus, Settings2 } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { PaymentDialog } from './components/PaymentDialog'
import { SettingsDialog } from './components/SettingsDialog'

export function Header() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const [open, setOpen] = useState<'pay' | 'settings' | null>(null)
  if (!center) return null
  if (center.status !== 'active') return <p className="max-w-xs rounded-xl border border-amber-200 bg-amber-50 px-3 py-2 text-[11px] text-amber-800">{t('cash.blockedNote')}</p>
  return (
    <div className="flex flex-wrap gap-2">
      <Button variant="outline" size="lg" onClick={() => setOpen('settings')}>
        <Settings2 aria-hidden />
        {t('cash.settings.open')}
      </Button>
      <Button size="lg" onClick={() => setOpen('pay')}>
        <Plus aria-hidden />
        {t('cash.pay.open')}
      </Button>
      <PaymentDialog open={open === 'pay'} centerId={center.id} onClose={() => setOpen(null)} />
      <SettingsDialog open={open === 'settings'} centerId={center.id} onClose={() => setOpen(null)} />
    </div>
  )
}
