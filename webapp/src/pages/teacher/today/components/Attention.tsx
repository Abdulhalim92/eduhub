/* «Требует внимания»: сегодняшние уроки, время которых прошло, а «Начать урок» не нажато. */
import { AlarmClock } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import type { ScheduleItem } from '../../api/types'
import { slotKey } from '../useOpenSlot'

export function Attention({ slots, busy, onOpen }: { slots: ScheduleItem[]; busy: string | null; onOpen: (s: ScheduleItem) => void }) {
  const { t } = useTranslation()
  if (slots.length === 0) return null
  return (
    <section className="flex flex-col gap-2" aria-labelledby="attention-title">
      <h2 id="attention-title" className="text-sm font-bold text-heading">
        {t('teacher.day.attention')}
      </h2>
      {slots.map(s => (
        <Panel key={slotKey(s)} className="flex items-center gap-3 border-amber-200 bg-amber-50 p-4">
          <AlarmClock className="size-5 shrink-0 text-amber-700" aria-hidden />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-heading">{t('teacher.day.unmarked', { time: s.startTime })}</div>
            <div className="truncate text-xs text-slate-600">{t('teacher.day.unmarkedSub', { group: s.groupName })}</div>
          </div>
          <Button size="sm" disabled={busy !== null} onClick={() => onOpen(s)}>
            {t('teacher.day.mark')}
          </Button>
        </Panel>
      ))}
    </section>
  )
}
