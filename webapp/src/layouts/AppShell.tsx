/* Каркас приложения, оформление как у кабинетов (frontend/): тёмный сайдбар слева от 1024 px; уже — шапка сверху и меню разделов внизу,
   как в мобильном приложении (NFR-CLI-020). Экран прокручивается целиком, меню снизу не перекрывает содержимое. */
import { Bell, CalendarDays } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, Outlet, useLocation } from 'react-router'
import { useActivePath, useScreen } from '@/app/route-handle'
import type { NavItem } from '@/app/navigation'
import { roleTitle } from '@/lib/role'
import { getSession } from '@/lib/session'
import { cn } from '@/lib/utils'
import { CenterSwitcher } from './CenterSwitcher'
import { InvitesBadge } from './InvitesBadge'
import { NavBadge } from './NavBadge'
import { useDocumentTitle } from './use-document-title'

/** notificationsTo — адрес экрана уведомлений роли: в шапке появляется колокольчик.
    profileTo — профиль не пунктом меню, а по аватару в шапке и в сайдбаре (как в мобильном приложении); на аватаре — число приглашений.
    Центр в шапке — переключатель, если та же роль есть в нескольких центрах. calendarTo — кнопка расписания недели (преподаватель). */
export function AppShell({ nav, notificationsTo, calendarTo, profileTo }: { nav: NavItem[]; notificationsTo?: string; calendarTo?: string; profileTo?: string }) {
  const { t } = useTranslation()
  const location = useLocation()
  const screen = useScreen()
  const title = screen ? t(screen.title) : t('app.name')
  useDocumentTitle(screen ? t(screen.title) : undefined)
  const session = getSession()

  return (
    <div className="flex h-dvh overflow-hidden">
      <Sidebar nav={nav} profileTo={profileTo} />
      <div className="flex min-w-0 flex-1 flex-col">
        <header className="z-10 flex h-14 shrink-0 items-center justify-between gap-3 border-b border-slate-200 bg-white px-4 sm:px-6 lg:h-16 2xl:px-8">
          <div className="flex min-w-0 items-center gap-2.5">
            <Logo className={cn('lg:hidden', calendarTo && 'max-sm:hidden')} />
            <h1 className="truncate text-base font-bold text-heading lg:text-lg">{title}</h1>
          </div>
          <div className="flex min-w-0 items-center gap-2">
            <CenterSwitcher className={cn(notificationsTo && 'max-sm:max-w-28')} />
            {calendarTo && <HeaderIcon to={calendarTo} label={t('layout.openSchedule')} current={location.pathname === calendarTo} icon={CalendarDays} />}
            {notificationsTo && (
              <Link
                to={notificationsTo}
                aria-label={t('notifications.open')}
                aria-current={location.pathname === notificationsTo ? 'page' : undefined}
                className="flex size-10 shrink-0 items-center justify-center rounded-xl text-slate-500 transition hover:bg-slate-100 hover:text-slate-700 aria-[current=page]:bg-brand-subtle aria-[current=page]:text-brand"
              >
                <Bell className="size-5" aria-hidden />
              </Link>
            )}
            {profileTo && session && (
              <Link
                to={profileTo}
                aria-label={t('layout.openProfile')}
                aria-current={location.pathname === profileTo ? 'page' : undefined}
                className="relative flex size-10 shrink-0 items-center justify-center rounded-full bg-brand-subtle text-xs font-bold text-brand transition hover:bg-brand-light aria-[current=page]:ring-2 aria-[current=page]:ring-brand lg:hidden"
              >
                {initials(session.name)}
                <InvitesBadge className="absolute -top-1 -right-1" />
              </Link>
            )}
          </div>
        </header>
        {/* key: при смене экрана область монтируется заново — прокрутка в начало, анимация появления */}
        <main key={location.pathname} className="flex-1 overflow-x-hidden overflow-y-auto overscroll-contain">
          <div className="mx-auto w-full max-w-5xl animate-fade-in px-4 pt-5 pb-24 sm:px-6 sm:pt-6 lg:pb-12 xl:pt-8">
            <Outlet />
          </div>
        </main>
        <BottomNav nav={nav} />
      </div>
    </div>
  )
}

/** Активен точный адрес раздела или его вложенный экран (кроме главной, иначе она горела бы всегда). */
const isActive = (item: NavItem, path: string, home: string) => path === item.to || (item.to !== home && path.startsWith(item.to + '/'))

function Sidebar({ nav, profileTo }: { nav: NavItem[]; profileTo?: string }) {
  const { t } = useTranslation()
  const path = useActivePath()
  const session = getSession()
  return (
    <aside className="hidden h-full w-64 shrink-0 flex-col justify-between border-r border-sidebar-border bg-sidebar p-4 text-sidebar-foreground lg:flex">
      <div className="flex min-h-0 flex-1 flex-col gap-4 overflow-y-auto overscroll-contain pr-1">
        <div className="px-2 py-1">
          <Link to={nav[0]?.to ?? '/'} className="flex items-center gap-2.5">
            <Logo />
            <span className="text-xl font-extrabold tracking-tight text-white">{t('app.name')}</span>
          </Link>
        </div>
        <nav aria-label={t('layout.mainNav')} className="flex flex-col gap-1 text-[13px]">
          {nav.map(item => {
            const active = isActive(item, path, nav[0].to)
            const Icon = item.icon
            return (
              <Link
                key={item.to}
                to={item.to}
                aria-current={active ? 'page' : undefined}
                className={cn(
                  'flex items-center gap-3 rounded-xl px-3 py-2 transition',
                  active ? 'bg-sidebar-accent font-semibold text-sidebar-accent-foreground' : 'font-medium hover:bg-white/10 hover:text-white',
                )}
              >
                <Icon className="size-4 shrink-0" aria-hidden />
                <span className="flex-1 truncate">{t(item.title)}</span>
                {item.badge && <NavBadge />}
              </Link>
            )
          })}
        </nav>
      </div>
      {session && <SidebarUser name={session.name} role={roleTitle(t, session)} profileTo={profileTo} />}
    </aside>
  )
}

/** Пользователь внизу сайдбара; с profileTo — ссылка на профиль. */
function SidebarUser({ name, role, profileTo }: { name: string; role: string; profileTo?: string }) {
  const { t } = useTranslation()
  const body = (
    <>
      <div className="relative flex size-9 shrink-0 items-center justify-center rounded-full bg-white/15 text-xs font-bold text-white">
        {initials(name)}
        {profileTo && <InvitesBadge className="absolute -top-1 -right-1 ring-sidebar" />}
      </div>
      <div className="min-w-0 leading-tight">
        <div className="truncate text-xs font-semibold text-white">{name}</div>
        <div className="truncate text-[10px] text-sidebar-muted">{role}</div>
      </div>
    </>
  )
  return profileTo ? (
    <Link to={profileTo} aria-label={t('layout.openProfile')} className="-mx-2 flex items-center gap-2.5 rounded-lg border-t border-white/10 px-2 pt-4 transition hover:bg-white/5">
      {body}
    </Link>
  ) : (
    <div className="flex items-center gap-2.5 border-t border-white/10 pt-4">{body}</div>
  )
}

/** Меню разделов на телефоне: подписи под значками, высота пальца, отступ под «полоску» iPhone. */
function BottomNav({ nav }: { nav: NavItem[] }) {
  const { t } = useTranslation()
  const path = useActivePath()
  return (
    <nav
      aria-label={t('layout.bottomNav')}
      className="fixed inset-x-0 bottom-0 z-20 border-t border-slate-200 bg-white/95 pb-[env(safe-area-inset-bottom)] backdrop-blur lg:hidden"
    >
      <ul className="mx-auto flex max-w-lg">
        {nav.map(item => {
          const active = isActive(item, path, nav[0].to)
          const Icon = item.icon
          return (
            <li key={item.to} className="flex-1">
              <Link
                to={item.to}
                aria-current={active ? 'page' : undefined}
                className={cn(
                  'flex h-16 flex-col items-center justify-center gap-1 text-[10px] font-semibold transition',
                  active ? 'text-brand' : 'text-slate-500 hover:text-slate-700',
                )}
              >
                <span className={cn('relative flex h-7 w-12 items-center justify-center rounded-full transition', active && 'bg-brand-subtle')}>
                  <Icon className="size-5" aria-hidden />
                  {item.badge && <NavBadge className="absolute -top-1 right-1" />}
                </span>
                <span className="max-w-full truncate px-1">{t(item.title)}</span>
              </Link>
            </li>
          )
        })}
      </ul>
    </nav>
  )
}

export function Logo({ className }: { className?: string }) {
  return (
    <span className={cn('flex size-8 shrink-0 items-center justify-center gap-0.5 rounded-lg bg-brand', className)} aria-hidden>
      <span className="h-4 w-1 rounded-full bg-white" />
      <span className="h-5 w-1 rounded-full bg-white" />
      <span className="h-3.5 w-1 rounded-full bg-white" />
    </span>
  )
}

const initials = (name: string) =>
  name
    .split(/\s+/)
    .filter(Boolean)
    .map(w => w[0])
    .join('')
    .slice(0, 2)
    .toUpperCase()

function HeaderIcon({ to, label, current, icon: Icon }: { to: string; label: string; current: boolean; icon: typeof Bell }) {
  return (
    <Link
      to={to}
      aria-label={label}
      aria-current={current ? 'page' : undefined}
      className="flex size-10 shrink-0 items-center justify-center rounded-xl text-slate-500 transition hover:bg-slate-100 hover:text-slate-700 aria-[current=page]:bg-brand-subtle aria-[current=page]:text-brand"
    >
      <Icon className="size-5" aria-hidden />
    </Link>
  )
}
