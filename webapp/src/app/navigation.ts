/* Разделы приложения по ролям (NFR-CLI-020): на телефоне — нижнее меню (не больше пяти пунктов), на ПК — боковое.
   Ученик, родитель и преподаватель — Web-приложение; владелец и администратор центра — кабинет центра (frontend/).
   У преподавателя пять рабочих разделов, как в мобильном приложении, а профиль открывается по аватару в шапке. */
import {
  BookOpen,
  CalendarCheck,
  CalendarDays,
  ClipboardCheck,
  FolderOpen,
  HandCoins,
  House,
  Layers,
  MessagesSquare,
  Users,
  Wallet,
  type LucideIcon,
} from 'lucide-react'
import type { ScreenKey } from './route-handle'

export type NavItem = {
  to: string
  title: ScreenKey
  icon: LucideIcon
  /** Счётчик у пункта меню: непрочитанные сообщения чата. */
  badge?: 'chats'
}

export type AppRole = 'student' | 'parent' | 'teacher'

export const NAV: Record<AppRole, NavItem[]> = {
  student: [
    { to: '/student', title: 'screens.home', icon: House },
    { to: '/student/study', title: 'screens.study', icon: BookOpen },
    { to: '/student/tests', title: 'screens.tests', icon: ClipboardCheck },
    { to: '/student/finance', title: 'screens.finance', icon: Wallet },
    { to: '/student/chats', title: 'screens.chats', icon: MessagesSquare, badge: 'chats' },
  ],
  parent: [
    { to: '/parent', title: 'screens.home', icon: House },
    { to: '/parent/children', title: 'screens.children', icon: Users },
    { to: '/parent/schedule', title: 'screens.schedule', icon: CalendarDays },
    { to: '/parent/finance', title: 'screens.finance', icon: Wallet },
    { to: '/parent/chats', title: 'screens.chats', icon: MessagesSquare, badge: 'chats' },
  ],
  teacher: [
    { to: '/teacher', title: 'screens.today', icon: CalendarCheck },
    { to: '/teacher/groups', title: 'screens.groups', icon: Layers },
    { to: '/teacher/materials', title: 'screens.materials', icon: FolderOpen },
    { to: '/teacher/chats', title: 'screens.chats', icon: MessagesSquare, badge: 'chats' },
    { to: '/teacher/income', title: 'screens.income', icon: HandCoins },
  ],
}

/** Профиль не в меню роли — ссылка по аватару в шапке. */
export const profileByAvatar = (role: AppRole) => !NAV[role].some(i => i.to === `/${role}/profile`)

const isAppRole = (role: string): role is AppRole => role in NAV

/** Куда попадает человек после входа: раздел своей роли; роли кабинета центра — на страницу со ссылкой в кабинет. */
export const homeFor = (role: string) => (isAppRole(role) ? NAV[role][0].to : '/cabinet')
