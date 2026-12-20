/* Шапка страницы центра: инициалы, название, «здоровье», тариф, контакты, последний вход и главная кнопка «Войти в кабинет». */
import { Clock, LogIn, MapPin, Phone, User } from 'lucide-react'
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { Panel } from '@/global/components/Panel'
import { StatusBadge } from '@/global/components/StatusBadge'
import type { CenterDto } from '@/features/centers/api/types'
import { centerHealth } from '@/features/centers/health'
import { useLoginLabel } from '@/features/centers/use-login-label'
import { formatDay } from '@/lib/format'
import { centerInitials } from '@/features/centers/initials'
import { cn } from '@/lib/utils'
import { PlanTag } from '../../components/cells'

export function CenterHeader({ c, onEnter }: { c: CenterDto; onEnter: () => void }) {
  const { t } = useTranslation()
  const loginLabel = useLoginLabel()
  const health = centerHealth(t, c)
  const pc = c.pendingChange
  return (
    <Panel className="flex flex-col gap-4 p-5 sm:flex-row sm:items-center sm:p-6">
      <div className="grid size-14 shrink-0 place-items-center rounded-2xl bg-brand-light text-lg font-extrabold text-brand-dark" aria-hidden>
        {centerInitials(c.name)}
      </div>
      <div className="min-w-0 flex-1">
        <div className="flex flex-wrap items-center gap-2">
          <h1 className="text-xl font-extrabold tracking-tight text-heading sm:text-2xl">{c.name}</h1>
          <StatusBadge tone={health.tone}>{health.label}</StatusBadge>
          <PlanTag plan={c.plan} />
        </div>
        <ul className="mt-2 flex flex-wrap gap-x-5 gap-y-1.5 text-xs text-slate-500">
          <Meta icon={<MapPin />}>{c.city}</Meta>
          <Meta icon={<User />}>{c.owner}</Meta>
          <Meta icon={<Phone />}>
            <a href={`tel:${c.phone.replace(/\s+/g, '')}`} className="hover:text-brand">
              {c.phone}
            </a>
          </Meta>
          <Meta icon={<Clock />}>{t('centerPage.login', { value: loginLabel(c) })}</Meta>
        </ul>
        {pc && (
          <p className={cn('mt-2 text-xs font-medium', pc.deferred && pc.overdue ? 'text-rose-600' : 'text-amber-700')}>
            {!pc.deferred
              ? t('centerPage.planPending', { plan: pc.planName })
              : pc.overdue
                ? t('centerPage.planOverdue', { plan: pc.planName })
                : t('centerPage.planDueBy', { plan: pc.planName, date: pc.dueAt ? formatDay(pc.dueAt) : '—' })}
          </p>
        )}
      </div>
      {c.status !== 'blocked' && (
        <Button size="lg" onClick={onEnter} title={t('support.enterMenuHint')} className="max-sm:w-full">
          <LogIn aria-hidden />
          {t('centerPage.enter')}
        </Button>
      )}
    </Panel>
  )
}

function Meta({ icon, children }: { icon: ReactNode; children: ReactNode }) {
  return (
    <li className="flex items-center gap-1.5 [&>svg]:size-3.5 [&>svg]:text-slate-400">
      {icon}
      {children}
    </li>
  )
}
