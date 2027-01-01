/* Входящие приглашения в штат центра (SYS-ACC-040): центр, роль, филиал, кто пригласил, срок. «Принять» добавляет центр
   и роль в список для переключения, «Отклонить» закрывает приглашение. Раздел виден, только когда приглашения есть. */
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { formatDay } from '@/lib/format'
import { roleLabel } from '@/lib/role'
import { useAcceptInviteMutation, useDeclineInviteMutation, useMyInvitesQuery } from '../api/profileApi'
import type { Invite } from '../api/types'

export function Invites() {
  const { t } = useTranslation()
  const q = useMyInvitesQuery()
  const items = q.data ?? []
  if (items.length === 0) return null
  return (
    <Panel className="p-5">
      <h2 className="text-sm font-bold text-heading">{t('profile.invites.title')}</h2>
      <p className="mt-1 text-xs text-slate-500">{t('profile.invites.hint')}</p>
      <ul className="mt-3 flex flex-col gap-2">
        {items.map(i => (
          <InviteRow key={i.id} invite={i} />
        ))}
      </ul>
    </Panel>
  )
}

function InviteRow({ invite: i }: { invite: Invite }) {
  const { t } = useTranslation()
  const [accept, a] = useAcceptInviteMutation()
  const [decline, d] = useDeclineInviteMutation()
  const busy = a.isLoading || d.isLoading
  const role = roleLabel(t, i.role, i.roleLabel)

  const act = async (run: () => Promise<unknown>, done: string) => {
    try {
      await run()
      toast.success(done)
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <li className="flex flex-col gap-3 rounded-xl border border-slate-200 px-4 py-3 sm:flex-row sm:items-center sm:justify-between">
      <div className="min-w-0">
        <div className="truncate text-sm font-semibold text-heading">{i.centerName}</div>
        <div className="text-xs text-slate-500">{[role, i.branchName].filter(Boolean).join(' · ')}</div>
        <div className="text-[11px] text-slate-500">{t('profile.invites.meta', { who: i.invitedBy, date: formatDay(i.expiresAt) })}</div>
      </div>
      <div className="flex shrink-0 gap-2">
        <Button variant="outline" disabled={busy} onClick={() => act(() => decline(i.id).unwrap(), t('profile.invites.declined'))}>
          {d.isLoading ? t('common.saving') : t('profile.invites.decline')}
        </Button>
        <Button disabled={busy} onClick={() => act(() => accept(i.id).unwrap(), t('profile.invites.accepted', { center: i.centerName, role }))}>
          {a.isLoading ? t('common.saving') : t('profile.invites.accept')}
        </Button>
      </div>
    </li>
  )
}
