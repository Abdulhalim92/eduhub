/* Главная родителя: приветствие, центр и роль, быстрые переходы в разделы. Сводка по детям появится вместе с экранами родителя.
   Приветствие (Greeting) — общее с главной ученика (pages/student/home). */
import { ChevronRight } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { NAV, type AppRole } from '@/app/navigation'
import { Panel } from '@/global/components/Panel'
import { roleLabel } from '@/lib/role'
import { getSession } from '@/lib/session'

export function Home({ role }: { role: AppRole }) {
  const { t } = useTranslation()
  // главная и профиль — не быстрые переходы: главная уже открыта, профиль всегда в меню
  const links = NAV[role].slice(1, -1)

  return (
    <div className="flex flex-col gap-4">
      <Greeting role={role} />
      <ul className="grid gap-3 sm:grid-cols-2">
        {links.map(item => {
          const Icon = item.icon
          return (
            <li key={item.to}>
              <Link to={item.to} className="block rounded-2xl outline-offset-2">
                <Panel className="flex items-center gap-3 p-4 transition hover:border-brand/40 hover:shadow-sm">
                  <span className="flex size-10 shrink-0 items-center justify-center rounded-xl bg-brand-subtle text-brand" aria-hidden>
                    <Icon className="size-5" />
                  </span>
                  <span className="flex-1 text-sm font-semibold text-heading">{t(item.title)}</span>
                  <ChevronRight className="size-4 text-slate-400" aria-hidden />
                </Panel>
              </Link>
            </li>
          )
        })}
      </ul>
    </div>
  )
}


/** Приветствие: имя, центр и роль. */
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
