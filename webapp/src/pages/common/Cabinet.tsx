/* Владелец и администратор центра вошли в приложение учеников и родителей: их рабочее место — кабинет центра (frontend/, NFR-CLI-010).
   Если у человека есть и другие роли (например, родитель), их можно выбрать при следующем входе по коду. */
import { Building2 } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { Button } from '@/components/ui/button'
import { roleLabel } from '@/lib/role'
import { clearSession, getSession } from '@/lib/session'
import { AuthLayout } from '@/pages/auth/components/AuthLayout'

const CABINET_URL = import.meta.env.VITE_CABINET_URL ?? 'http://localhost:5173'

export function Cabinet() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const session = getSession()
  const logout = () => {
    clearSession()
    navigate('/login', { replace: true })
  }
  return (
    <AuthLayout title={t('cabinet.title')}>
      <div className="flex flex-col items-center gap-4 text-center">
        <Building2 className="size-12 text-brand" aria-hidden />
        <p className="text-sm text-slate-600">{t('cabinet.text', { role: roleLabel(t, session?.role ?? '', session?.roleLabel) })}</p>
        <Button asChild size="lg" className="w-full">
          <a href={CABINET_URL}>{t('cabinet.open')}</a>
        </Button>
        <Button variant="outline" size="lg" className="w-full" onClick={logout}>
          {t('profile.logout')}
        </Button>
      </div>
    </AuthLayout>
  )
}
