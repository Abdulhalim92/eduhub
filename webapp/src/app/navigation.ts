/* Разделы приложения по ролям (NFR-CLI-020): на телефоне — нижнее меню (не больше пяти пунктов), на ПК — боковое.
   Ученик и родитель — Web-приложение; преподаватель — после серверной роли teacher; владелец и администратор центра — кабинет центра (frontend/). */
import { BookOpen, CalendarCheck, CalendarDays, CircleUser, ClipboardCheck, HandCoins, House, Layers, Users, Wallet, type LucideIcon } from 'lucide-react'
import type { ScreenKey } from './route-handle'

export type NavItem = {
  to: string
  title: ScreenKey
  icon: LucideIcon
}

export type AppRole = 'student' | 'parent' | 'teacher'

export const NAV: Record<AppRole, NavItem[]> = {
  student: [
    { to: '/student', title: 'screens.home', icon: House },
    { to: '/student/study', title: 'screens.study', icon: BookOpen },
    { to: '/student/tests', title: 'screens.tests', icon: ClipboardCheck },
    { to: '/student/finance', title: 'screens.finance', icon: Wallet },
    { to: '/student/profile', title: 'screens.profile', icon: CircleUser },
  ],
  parent: [
    { to: '/parent', title: 'screens.home', icon: House },
    { to: '/parent/children', title: 'screens.children', icon: Users },
    { to: '/parent/schedule', title: 'screens.schedule', icon: CalendarDays },
    { to: '/parent/finance', title: 'screens.finance', icon: Wallet },
    { to: '/parent/profile', title: 'screens.profile', icon: CircleUser },
  ],
  teacher: [
    { to: '/teacher', title: 'screens.today', icon: CalendarCheck },
    { to: '/teacher/groups', title: 'screens.groups', icon: Layers },
    { to: '/teacher/income', title: 'screens.income', icon: HandCoins },
    { to: '/teacher/profile', title: 'screens.profile', icon: CircleUser },
  ],
}

const isAppRole = (role: string): role is AppRole => role in NAV

/** Куда попадает человек после входа: раздел своей роли; роли кабинета центра — на страницу со ссылкой в кабинет. */
export const homeFor = (role: string) => (isAppRole(role) ? NAV[role][0].to : '/cabinet')
