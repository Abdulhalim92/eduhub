/* «Требует внимания»: сегодняшние уроки, время которых прошло, а «Начать урок» не нажато, и входящие приглашения в штат центра
   (SYS-ACC-040; ответ на них — в профиле). */
import { AlarmClock, MailPlus } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import type { ScheduleItem } from '../../api/types'
import { slotKey } from '../useOpenSlot'

type Props = { slots: ScheduleItem[]; invites: number; busy: string | null; onOpen: (s: ScheduleItem) => void }

export function Attention({ slots, invites, busy, onOpen }: Props) {
  const { t } = useTranslation()
  if (slots.length === 0 && invites === 0) return null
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
      {invites > 0 && (
        <Panel className="flex items-center gap-3 border-brand/30 bg-brand-subtle p-4">
          <MailPlus className="size-5 shrink-0 text-brand" aria-hidden />
          <div className="min-w-0 flex-1">
            <div className="text-sm font-semibold text-heading">{t('teacher.day.invites', { count: invites })}</div>
            <div className="truncate text-xs text-slate-600">{t('teacher.day.invitesSub')}</div>
          </div>
          <Button size="sm" variant="outline" asChild>
            <Link to="/teacher/profile">{t('teacher.day.invitesOpen')}</Link>
          </Button>
        </Panel>
      )}
    </section>
  )
}
