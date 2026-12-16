/* Ячейки групп: статус, заполненность с меткой «Мало» (lowFill решает сервер), дни и время. */
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { Group } from '../api/types'

export function GroupStatusBadge({ status }: { status: Group['status'] }) {
  const { t } = useTranslation()
  return status === 'active' ? <StatusBadge tone="emerald">{t('groups.status.active')}</StatusBadge> : <StatusBadge tone="slate">{t('groups.status.archived')}</StatusBadge>
}

export function Fill({ g }: { g: Group }) {
  const { t } = useTranslation()
  return (
    <span className="inline-flex items-center gap-2 tabular-nums text-slate-700">
      {g.members} / {g.capacity}
      {g.lowFill && <StatusBadge tone="amber">{t('groups.lowFill')}</StatusBadge>}
    </span>
  )
}

export function When({ g }: { g: Group }) {
  return (
    <span className="whitespace-nowrap text-slate-600">
      {g.schedule}
      <span className="block text-[11px] text-slate-400">
        {g.startTime}–{g.endTime}
      </span>
    </span>
  )
}
