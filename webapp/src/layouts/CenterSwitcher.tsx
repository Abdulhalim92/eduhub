/* Центр в шапке. Если у человека та же роль в нескольких центрах (преподаватель ведёт в двух центрах, BR-040), название
   становится кнопкой: окно со списком центров, выбор — переключение сессии (useSwitchMembership). Иначе — просто название.
   Смена роли остаётся в профиле. Список — из GET /me; пока он грузится или недоступен, показывается название из сессии. */
import { Check, ChevronsUpDown } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { FormDialog } from '@/global/components/FormDialog'
import { getSession } from '@/lib/session'
import { cn } from '@/lib/utils'
import { useMeQuery } from '@/pages/auth/api/authApi'
import { membershipKey, useSwitchMembership } from '@/pages/profile/useSwitchMembership'

export function CenterSwitcher({ className }: { className?: string }) {
  const { t } = useTranslation()
  const session = getSession()
  const me = useMeQuery()
  const { switchTo, isCurrent, pendingKey, busy } = useSwitchMembership()
  const [open, setOpen] = useState(false)

  if (!session?.centerName) return null
  const centers = (me.data?.memberships ?? []).filter(m => m.role === session.role)
  if (centers.length < 2) return <span className={cn('max-w-40 truncate text-xs text-slate-500', className)}>{session.centerName}</span>

  return (
    <>
      <button
        type="button"
        onClick={() => setOpen(true)}
        aria-label={t('layout.switchCenter', { center: session.centerName })}
        className={cn('flex h-10 max-w-44 items-center gap-1 rounded-xl px-2 text-xs font-semibold text-slate-600 transition hover:bg-slate-100', className)}
      >
        <span className="truncate">{session.centerName}</span>
        <ChevronsUpDown className="size-3.5 shrink-0 text-slate-400" aria-hidden />
      </button>
      <FormDialog open={open} busy={busy} onClose={() => setOpen(false)} title={t('layout.centers')} text={t('layout.centersHint')}>
        <ul className="flex flex-col gap-2">
          {centers.map(m => {
            const key = membershipKey(m)
            const current = isCurrent(m)
            return (
              <li key={key}>
                <button
                  type="button"
                  disabled={current || busy}
                  aria-current={current ? 'true' : undefined}
                  onClick={async () => (await switchTo(m)) && setOpen(false)}
                  className={cn(
                    'flex min-h-12 w-full items-center justify-between gap-3 rounded-xl border px-4 py-3 text-left text-sm font-semibold text-heading transition',
                    current ? 'border-brand/40 bg-brand-subtle' : 'border-slate-200 bg-white hover:border-brand/50 disabled:opacity-60',
                  )}
                >
                  <span className="truncate">{m.tenantName}</span>
                  {current ? (
                    <Check className="size-4 shrink-0 text-brand" aria-label={t('profile.current')} />
                  ) : (
                    pendingKey === key && <span className="text-xs font-normal text-slate-400">{t('auth.sms.submitting')}</span>
                  )}
                </button>
              </li>
            )
          })}
        </ul>
      </FormDialog>
    </>
  )
}
