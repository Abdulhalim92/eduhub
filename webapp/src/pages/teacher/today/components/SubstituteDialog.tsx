/* «Подробнее о замене» (по образцу substitution_info_screen.dart): группа, когда и где, основной преподаватель, правила
   замены и действие слота (начать урок или открыть журнал). Причину замены сервер преподавателю не отдаёт (CTR-SCH-020). */
import { Info } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { DialogFooter } from '@/components/ui/dialog'
import { FormDialog } from '@/global/components/FormDialog'
import { StatusBadge } from '@/global/components/StatusBadge'
import { parseDay, useDates } from '@/lib/dates'
import type { ScheduleItem } from '../../api/types'
import { timeRange } from '../../lib/time'
import { slotAction } from '../useOpenSlot'

type Props = { slot: ScheduleItem | null; busy: boolean; onClose: () => void; onOpen: (s: ScheduleItem) => void }

export function SubstituteDialog({ slot, busy, onClose, onOpen }: Props) {
  const { t } = useTranslation()
  const dates = useDates()
  if (!slot) return null
  const action = slotAction(slot)
  const where = [slot.branch, slot.room].filter(Boolean).join(' · ')
  const points = [t('teacher.day.substitutePoint1'), t('teacher.day.substitutePoint2'), t('teacher.day.substitutePoint3')]

  return (
    <FormDialog open busy={busy} onClose={onClose} title={t('teacher.day.substituteMore')}>
      <div className="flex flex-col gap-4">
        <div className="rounded-xl border border-slate-200 p-4">
          <div className="flex items-start justify-between gap-3">
            <div className="min-w-0">
              <div className="truncate text-base font-extrabold text-heading">{slot.groupName}</div>
              <div className="text-sm text-slate-600 first-letter:uppercase">
                {dates.weekdayDay(parseDay(slot.date))} · <span className="tabular-nums">{timeRange(slot.startTime, slot.durationMin)}</span>
              </div>
              {where && <div className="text-sm text-slate-500">{where}</div>}
            </div>
            <StatusBadge tone="amber">{t('teacher.day.substitute')}</StatusBadge>
          </div>
          {slot.mainTeacher && (
            <div className="mt-3 border-t border-slate-100 pt-3 text-sm">
              <span className="text-slate-500">{t('teacher.day.substituteMain')}: </span>
              <span className="font-semibold text-heading">{slot.mainTeacher}</span>
            </div>
          )}
        </div>
        <div>
          <h3 className="text-sm font-bold text-heading">{t('teacher.day.substituteKnow')}</h3>
          <ul className="mt-2 flex flex-col gap-2">
            {points.map(p => (
              <li key={p} className="flex gap-2 text-sm text-slate-600">
                <Info className="mt-0.5 size-4 shrink-0 text-amber-600" aria-hidden />
                {p}
              </li>
            ))}
          </ul>
        </div>
      </div>
      <DialogFooter>
        <Button type="button" variant="outline" size="lg" onClick={onClose} disabled={busy}>
          {t('common.close')}
        </Button>
        {action !== 'none' && (
          <Button type="button" size="lg" disabled={busy} onClick={() => onOpen(slot)}>
            {action === 'start' ? (busy ? t('teacher.day.starting') : t('teacher.day.start')) : t('teacher.day.openJournal')}
          </Button>
        )}
      </DialogFooter>
    </FormDialog>
  )
}
