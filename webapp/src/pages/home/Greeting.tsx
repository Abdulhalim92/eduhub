/* Приветствие на главной ученика и родителя: имя, центр и роль. */
import { useTranslation } from 'react-i18next'
import type { AppRole } from '@/app/navigation'
import { Panel } from '@/global/components/Panel'
import { roleLabel } from '@/lib/role'
import { getSession } from '@/lib/session'

export function Greeting({ role }: { role: AppRole }) {
  const { t } = useTranslation()
  const session = getSession()
  return (
    <Panel className="bg-brand p-5 text-white sm:p-6">
      <h2 className="text-xl font-extrabold tracking-tight sm:text-2xl">{t('home.hello', { name: session?.name ?? '' })}</h2>
      <p className="mt-1 text-sm text-white/80">{t('home.center', { center: session?.centerName ?? '', role: roleLabel(t, role) })}</p>
    </Panel>
  )
}
