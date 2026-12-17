/* Смена кассы: кто и с какого времени работает, «Открыть смену» / «Закрыть смену». Наличные принимаются в открытую смену. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatDateTime } from '@/lib/format'
import { useCurrentShift } from '../use-current-shift'
import { CloseShiftDialog, OpenShiftDialog } from './ShiftDialogs'

export function ShiftCard() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const shift = useCurrentShift()
  const [opening, setOpening] = useState(false)
  const [closing, setClosing] = useState(false)
  if (!center) return null
  const writable = center.status === 'active'
  return (
    <Panel className="flex flex-wrap items-center justify-between gap-4 p-5" aria-label={t('cash.shift.label')}>
      <div className="flex flex-wrap items-center gap-3">
        {shift ? <StatusBadge tone="emerald">{t('cash.shift.isOpen')}</StatusBadge> : <StatusBadge tone="slate">{t('cash.shift.isClosed')}</StatusBadge>}
        <span className="text-xs text-slate-600">
          {shift ? t('cash.shift.since', { name: shift.cashierName, at: formatDateTime(shift.openedAt) }) : t('cash.shift.closedHint')}
        </span>
      </div>
      {writable &&
        (shift ? (
          <Button variant="outline" size="sm" onClick={() => setClosing(true)}>
            {t('cash.shift.close')}
          </Button>
        ) : (
          <Button size="sm" onClick={() => setOpening(true)}>
            {t('cash.shift.open')}
          </Button>
        ))}
      <OpenShiftDialog open={opening} centerId={center.id} onClose={() => setOpening(false)} />
      <CloseShiftDialog shift={closing ? shift : null} centerId={center.id} onClose={() => setClosing(false)} />
    </Panel>
  )
}
