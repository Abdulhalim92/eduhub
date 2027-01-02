/* «Написать администратору»: открывает диалог с администратором активного центра (иначе с владельцем) из контактов
   чата (BR-049); если такого нет — «Новый чат» с фильтром «Сотрудники центра». Диалог создаёт или находит сервер. */
import { MessageSquare } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { getSession } from '@/lib/session'
import { cn } from '@/lib/utils'
import { useLazyContactsQuery, useOpenDialogMutation } from '../api/chatApi'
import { pickAdmin } from '../lib/chat'
import { ContactPicker } from './ContactPicker'

export function WriteAdmin({ base, className, onDone }: { base: string; className?: string; onDone?: () => void }) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const [loadContacts] = useLazyContactsQuery()
  const [open] = useOpenDialogMutation()
  const [busy, setBusy] = useState(false)
  const [picking, setPicking] = useState(false)

  const go = async () => {
    const centerId = getSession()?.centerId
    if (busy || !centerId) return
    setBusy(true)
    try {
      const contacts = await loadContacts(undefined, true).unwrap()
      const admin = pickAdmin(contacts, centerId)
      if (!admin) {
        setPicking(true)
        return
      }
      const d = await open(admin.accountId).unwrap()
      onDone?.()
      navigate(`${base}/${d.id}`, { state: { peer: d.peer } })
    } catch (err) {
      toast.error(errorMessage(err, t('chats.writeAdminError')))
    } finally {
      setBusy(false)
    }
  }

  return (
    <>
      <button type="button" onClick={go} disabled={busy} className={cn('inline-flex items-center gap-1.5 text-xs font-semibold text-brand hover:underline disabled:opacity-60', className)}>
        <MessageSquare className="size-4" aria-hidden />
        {busy ? t('chats.opening') : t('chats.writeAdmin')}
      </button>
      {picking && (
        <ContactPicker
          base={base}
          initialRole="staff"
          onClose={() => {
            setPicking(false)
            onDone?.()
          }}
        />
      )}
    </>
  )
}
