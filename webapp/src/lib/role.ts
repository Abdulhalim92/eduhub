/* Подпись роли на языке интерфейса: сервер присылает русскую подпись, а приложение двуязычное —
   известные роли берём из своего словаря по коду, подпись сервера — только для незнакомой роли. */
import type { TFunction } from 'i18next'
import { useTranslation } from 'react-i18next'
import type { Translation } from '@/i18n/locales/ru'

type RoleCode = keyof Translation['auth']['roles']

const ROLES = ['owner', 'admin', 'center_admin', 'teacher', 'student', 'parent', 'superadmin'] as const satisfies readonly RoleCode[]
const isRole = (role: string): role is RoleCode => (ROLES as readonly string[]).includes(role)

export const roleLabel = (t: TFunction, role: string, fromServer = '') => (isRole(role) ? t(`auth.roles.${role}`) : fromServer || role)

export function useRoleLabel() {
  const { t } = useTranslation()
  return (role: string, fromServer?: string) => roleLabel(t, role, fromServer)
}

/** «Ученик · Центр „Илм“» для карточки пользователя. */
export const roleTitle = (t: TFunction, s: { role: string; roleLabel?: string; centerName?: string }) =>
  [roleLabel(t, s.role, s.roleLabel), s.centerName].filter(Boolean).join(' · ')
