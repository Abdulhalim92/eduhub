/* Переключение центра и роли (BR-035, BR-040): POST /auth/membership с текущим токеном; новая сессия заменяет прежнюю,
   кеш данных сбрасывается, чтобы данные прежнего центра не мелькнули в новом. Общий для профиля и переключателя в шапке. */
import { useTranslation } from 'react-i18next'
import { useDispatch } from 'react-redux'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { baseApi } from '@/api/baseApi'
import { errorMessage } from '@/api/errors'
import { homeFor } from '@/app/navigation'
import type { AppDispatch } from '@/app/store'
import { roleLabel } from '@/lib/role'
import { getSession, saveSession } from '@/lib/session'
import { useSelectMembershipMutation } from '@/pages/auth/api/authApi'
import type { Membership } from '@/pages/auth/api/types'

export const membershipKey = (m: Pick<Membership, 'tenantId' | 'role'>) => `${m.tenantId}:${m.role}`

export function useSwitchMembership() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const dispatch = useDispatch<AppDispatch>()
  const [select, state] = useSelectMembershipMutation()
  const session = getSession()

  const isCurrent = (m: Membership) => m.tenantId === session?.centerId && m.role === session?.role
  const pendingKey = state.isLoading && state.originalArgs ? membershipKey(state.originalArgs) : null

  /** true — переключились; false — ошибка показана уведомлением. */
  const switchTo = async (m: Membership) => {
    try {
      const r = await select({ tenantId: m.tenantId, role: m.role }).unwrap()
      saveSession(r.session, r.token, r.refreshToken)
      dispatch(baseApi.util.resetApiState())
      toast.success(t('profile.switched', { role: roleLabel(t, m.role), center: m.tenantName }))
      navigate(homeFor(m.role), { replace: true })
      return true
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
      return false
    }
  }

  return { switchTo, isCurrent, pendingKey, busy: state.isLoading }
}
