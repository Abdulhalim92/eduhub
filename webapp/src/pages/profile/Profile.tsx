/* Профиль: кто вошёл, переключение центра и роли (BR-035, BR-040 — человек может быть и учеником, и родителем), язык, выход.
   Список членств — GET /me; переключение — useSwitchMembership (POST /auth/membership).
   При входе по номеру телефона (SYS-ACC-050) — фото, имя, смена номера с кодом, язык сохраняется и на сервере; ученик видит
   фото, которое загрузил родитель (BR-050). Входящие приглашения в штат центра (SYS-ACC-040) — отдельным разделом.
   Вход без аккаунта (логин сотрудника) профиля на сервере не имеет (403): тогда — данные сессии без правки. */
import { Check } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { errorMessage, isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { LanguageSwitch } from '@/global/components/LanguageSwitch'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { formatPhone } from '@/lib/format'
import { roleLabel } from '@/lib/role'
import { clearSession, getSession, saveSession } from '@/lib/session'
import { cn } from '@/lib/utils'
import { useMeQuery } from '@/pages/auth/api/authApi'
import { useConfirmAvatarMutation, useDeleteAvatarMutation, useMyProfileQuery, useRequestAvatarMutation, useUpdateProfileMutation } from './api/profileApi'
import type { MyProfile } from './api/types'
import { WriteAdmin } from '@/pages/chats/components/WriteAdmin'
import { Invites } from './components/Invites'
import { LogoutButton } from './components/LogoutButton'
import { PasswordDialog } from './components/PasswordDialog'
import { TeacherWork } from './components/TeacherWork'
import { NameForm } from './components/NameForm'
import { PhoneDialog } from './components/PhoneDialog'
import { PhotoEditor } from './components/PhotoEditor'
import { uploadPhoto } from './lib/photo'
import { membershipKey, useSwitchMembership } from './useSwitchMembership'

export function Profile() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const session = getSession()
  const me = useMeQuery()
  const profile = useMyProfileQuery()
  const [update] = useUpdateProfileMutation()
  const { switchTo, isCurrent, pendingKey, busy: switching } = useSwitchMembership()
  const [changingPassword, setChangingPassword] = useState(false)
  // вход по выданному логину (не по номеру телефона): только у него есть пароль; окончательно решает сервер (409)
  const staffLogin = !!session && !session.login.startsWith('+')
  const noProfile = isApiError(profile.error) && profile.error.code === 'FORBIDDEN'

  // кеш данных сбрасывает экран входа: здесь сброс заставил бы профиль перезапросить /me уже без токена
  const logout = () => {
    clearSession()
    navigate('/login', { replace: true })
  }

  if (!session) return null

  return (
    <div className="flex flex-col gap-4">
      {profile.data ? (
        <AccountEditor profile={profile.data} />
      ) : (
        <Panel className="p-5">
          <h2 className="text-sm font-bold text-heading">{t('profile.account')}</h2>
          <dl className="mt-3 grid gap-3 text-sm sm:grid-cols-2">
            <Row label={t('profile.name')} value={me.data?.name ?? session.name} />
            <Row label={t('profile.phone')} value={formatPhone(me.data?.phone ?? session.login)} />
            <Row label={t('profile.center')} value={session.centerName} />
            <Row label={t('profile.role')} value={roleLabel(t, session.role, session.roleLabel)} />
          </dl>
          {profile.error && !noProfile && (
            <div className="mt-3">
              <QueryError error={profile.error} onRetry={() => profile.refetch()} />
            </div>
          )}
        </Panel>
      )}

      <Invites />

      {session.role === 'teacher' && (
        <TeacherWork
          centerName={session.centerName}
          otherCenters={[...new Set((me.data?.memberships ?? []).filter(m => m.role === 'teacher' && m.tenantName !== session.centerName).map(m => m.tenantName))]}
        />
      )}

      {staffLogin && (
        <Panel className="flex items-center justify-between gap-3 p-4 sm:p-5">
          <div className="min-w-0">
            <h2 className="text-sm font-bold text-heading">{t('profile.password.title')}</h2>
            <p className="mt-0.5 text-xs text-slate-500">{t('profile.password.hint', { login: session.login })}</p>
          </div>
          <Button variant="outline" className="shrink-0" onClick={() => setChangingPassword(true)}>
            {t('profile.password.open')}
          </Button>
        </Panel>
      )}
      {changingPassword && <PasswordDialog onClose={() => setChangingPassword(false)} />}

      {session.role === 'teacher' && (
        <Panel className="flex items-center justify-between gap-3 p-4 sm:p-5">
          <p className="text-xs text-slate-600">{t('profile.writeAdminHint')}</p>
          <WriteAdmin base="/teacher/chats" className="shrink-0" />
        </Panel>
      )}

      <Panel className="p-5">
        <h2 className="text-sm font-bold text-heading">{t('profile.roles')}</h2>
        <p className="mt-1 text-xs text-slate-500">{t('profile.rolesHint')}</p>
        {me.error && !me.data ? (
          <div className="mt-3">
            <QueryError error={me.error} onRetry={() => me.refetch()} />
          </div>
        ) : !me.data ? (
          <div className="mt-3 h-16 animate-pulse rounded-xl bg-slate-100" aria-busy />
        ) : (
          <ul className="mt-3 flex flex-col gap-2">
            {me.data.memberships.map(m => {
              const key = membershipKey(m)
              const current = isCurrent(m)
              return (
                <li key={key}>
                  <button
                    type="button"
                    disabled={current || switching}
                    onClick={() => switchTo(m)}
                    aria-label={current ? undefined : t('profile.switch', { center: m.tenantName, role: roleLabel(t, m.role) })}
                    aria-current={current ? 'true' : undefined}
                    className={cn(
                      'flex min-h-14 w-full items-center justify-between gap-3 rounded-xl border px-4 py-3 text-left transition',
                      current ? 'border-brand/40 bg-brand-subtle' : 'border-slate-200 bg-white hover:border-brand/50 disabled:opacity-60',
                    )}
                  >
                    <span className="min-w-0">
                      <span className="block truncate text-sm font-semibold text-heading">{m.tenantName}</span>
                      <span className="block text-xs text-slate-500">{roleLabel(t, m.role)}</span>
                    </span>
                    {current ? (
                      <span className="flex items-center gap-1 text-xs font-semibold text-brand">
                        <Check className="size-4" aria-hidden />
                        {t('profile.current')}
                      </span>
                    ) : (
                      pendingKey === key && <span className="text-xs text-slate-400">{t('auth.sms.submitting')}</span>
                    )}
                  </button>
                </li>
              )
            })}
          </ul>
        )}
      </Panel>

      <Panel className="flex flex-col gap-3 p-5 sm:flex-row sm:items-center sm:justify-between">
        <h2 className="text-sm font-bold text-heading">{t('profile.language')}</h2>
        <LanguageSwitch
          className="w-full sm:w-auto"
          onChange={lng => {
            if (profile.data) update({ language: lng }).unwrap().catch(e => toast.error(errorMessage(e, t('common.saveError'))))
          }}
        />
      </Panel>

      <LogoutButton onLogout={logout} />
    </div>
  )
}

function Row({ label, value }: { label: string; value: string }) {
  return (
    <div className="min-w-0">
      <dt className="text-xs text-slate-500">{label}</dt>
      <dd className="truncate font-semibold text-heading">{value || '—'}</dd>
    </div>
  )
}

/** Свой профиль при входе по номеру телефона: фото, имя, номер со сменой по коду; центр и роль — из сессии. */
function AccountEditor({ profile: p }: { profile: MyProfile }) {
  const { t } = useTranslation()
  const session = getSession()
  const [update] = useUpdateProfileMutation()
  const [requestAvatar] = useRequestAvatarMutation()
  const [confirmAvatar] = useConfirmAvatarMutation()
  const [deleteAvatar] = useDeleteAvatarMutation()
  const [changingPhone, setChangingPhone] = useState(false)
  // имя и номер в шапке берутся из сессии: после правки обновляем и её (токены не меняются)
  const patchSession = (patch: { name?: string; login?: string }) => {
    const s = getSession()
    if (s) saveSession({ ...s, ...patch })
  }
  const name = p.displayName || session?.name || ''

  return (
    <Panel className="flex flex-col gap-4 p-5">
      <h2 className="text-sm font-bold text-heading">{t('profile.account')}</h2>
      <PhotoEditor
        name={name}
        url={p.avatarUrl}
        hint={t('profile.photo.hint')}
        onPick={file => uploadPhoto(file, r => requestAvatar(r).unwrap(), fid => confirmAvatar(fid).unwrap())}
        onRemove={() => deleteAvatar().unwrap()}
      />
      <NameForm
        id="pr-name"
        label={t('profile.name')}
        value={p.displayName}
        onSave={async n => {
          await update({ displayName: n }).unwrap()
          patchSession({ name: n })
        }}
      />
      <div className="flex items-center justify-between gap-3">
        <Row label={t('profile.phone')} value={formatPhone(p.phone)} />
        <Button variant="outline" onClick={() => setChangingPhone(true)}>
          {t('profile.phoneChange.open')}
        </Button>
      </div>
      {session && (
        <dl className="grid gap-3 text-sm sm:grid-cols-2">
          <Row label={t('profile.center')} value={session.centerName} />
          <Row label={t('profile.role')} value={roleLabel(t, session.role, session.roleLabel)} />
        </dl>
      )}
      {p.studentPhotoUrl && (
        <div className="flex items-center gap-3 rounded-xl bg-slate-50 px-3 py-2">
          <img src={p.studentPhotoUrl} alt={t('profile.photo.fromParent')} className="size-12 rounded-full object-cover" />
          <p className="text-xs text-slate-600">{t('profile.photo.fromParentHint')}</p>
        </div>
      )}
      {changingPhone && (
        <PhoneDialog
          onClose={() => setChangingPhone(false)}
          onChanged={np => {
            patchSession({ login: np.phone })
            setChangingPhone(false)
          }}
        />
      )}
    </Panel>
  )
}
