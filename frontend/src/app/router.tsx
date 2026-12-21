/* Маршруты. Адреса прототипа (#/centers, eduhub.html#/center-groups?center=1) заменены на обычные пути:
   /platform/… — кабинет платформы, /center/… — кабинет центра. Пока экран не перенесён, на его месте ScreenPlaceholder. */
import type { ComponentType } from 'react'
import { createBrowserRouter, Navigate, type RouteObject } from 'react-router'
import { ScreenPlaceholder } from '@/global/components/ScreenPlaceholder'
import { CabinetIndexRedirect, CenterLayout } from '@/layouts/center/CenterLayout'
import { PlatformLayout } from '@/layouts/platform/PlatformLayout'
import { Login } from '@/pages/auth/login/Login'
import { Register } from '@/pages/auth/register/Register'
import { LoadingScreen } from './LoadingScreen'
import { NotFound } from './NotFound'
import { RequireSession } from './RequireSession'
import type { RouteHandle, ScreenKey } from './route-handle'

/** Экран загружается отдельным файлом при первом переходе на него: начальная загрузка меньше. */
function page<K extends string>(load: () => Promise<Record<K, ComponentType>>, name: K) {
  return async () => ({ Component: (await load())[name] })
}

/** Экран-заглушка: заголовок, файл прототипа (относительно src/js/views/), родитель для дочерних страниц. */
function screen(title: ScreenKey, prototype: string, parent?: RouteHandle['parent']): Pick<RouteObject, 'element' | 'handle'> {
  const handle: RouteHandle = { title, prototype, parent }
  return { element: <ScreenPlaceholder />, handle }
}

const centers = { title: 'screens.platform.centers', to: '/platform/centers' } as const
const marketplace = { title: 'screens.platform.marketplace', to: '/platform/marketplace' } as const
const courses = { title: 'screens.center.courses', to: '/center/courses' } as const
const groups = { title: 'screens.center.groups', to: '/center/groups' } as const

export const routes: RouteObject[] = [
  // до шага авторизации стартовый экран — кабинет платформы; затем — по роли пользователя
  { path: '/', element: <Navigate to="/platform" replace /> },
  // страницы без кабинета: вход по SMS-коду (SYS-ACC-030) и по паролю (SYS-ACC-010), заявка центра (PLT-CTR-070)
  { path: '/login', element: <Login /> },
  { path: '/register', element: <Register /> },
  {
    path: '/platform',
    element: (
      <RequireSession>
        <PlatformLayout />
      </RequireSession>
    ),
    HydrateFallback: LoadingScreen,
    children: [
      { index: true, lazy: page(() => import('@/pages/platform/home/Home'), 'Home'), handle: { title: 'screens.platform.home' } satisfies RouteHandle },
      { path: 'centers', lazy: page(() => import('@/pages/platform/centers/Centers'), 'Centers'), handle: { title: 'screens.platform.centers' } satisfies RouteHandle },
      { path: 'centers/new', lazy: page(() => import('@/pages/platform/centers/new/CenterNew'), 'CenterNew'), handle: { title: 'screens.platform.centerNew', parent: centers } satisfies RouteHandle },
      { path: 'centers/:centerId', lazy: page(() => import('@/pages/platform/centers/center/CenterPage'), 'CenterPage'), handle: { title: 'screens.platform.center', parent: centers } satisfies RouteHandle },
      { path: 'requests', lazy: page(() => import('@/pages/platform/requests/Requests'), 'Requests'), handle: { title: 'screens.platform.requests' } satisfies RouteHandle },
      { path: 'centers/:centerId/people', lazy: page(() => import('@/pages/platform/centers/people/CenterPeople'), 'CenterPeople'), handle: { title: 'screens.platform.centerPeople', parent: centers } satisfies RouteHandle },
      { path: 'moderation', lazy: page(() => import('@/pages/platform/moderation/Moderation'), 'Moderation'), handle: { title: 'screens.platform.moderation' } satisfies RouteHandle },
      { path: 'expiring', lazy: page(() => import('@/pages/platform/expiring/Expiring'), 'Expiring'), handle: { title: 'screens.platform.expiring' } satisfies RouteHandle },
      { path: 'churn', lazy: page(() => import('@/pages/platform/churn/Churn'), 'Churn'), handle: { title: 'screens.platform.churn' } satisfies RouteHandle },
      { path: 'limits', lazy: page(() => import('@/pages/platform/limits/Limits'), 'Limits'), handle: { title: 'screens.platform.limits' } satisfies RouteHandle },
      { path: 'plans', lazy: page(() => import('@/pages/platform/plans/Plans'), 'Plans'), handle: { title: 'screens.platform.plans' } satisfies RouteHandle },
      { path: 'billing', lazy: page(() => import('@/pages/platform/billing/Billing'), 'Billing'), handle: { title: 'screens.platform.billing' } satisfies RouteHandle },
      { path: 'marketplace', lazy: page(() => import('@/pages/platform/marketplace/Marketplace'), 'Marketplace'), handle: { title: 'screens.platform.marketplace' } satisfies RouteHandle },
      { path: 'marketplace/courses/:courseId', lazy: page(() => import('@/pages/platform/marketplace/course/Course'), 'Course'), handle: { title: 'screens.platform.course', parent: marketplace } satisfies RouteHandle },
      { path: 'sms', lazy: page(() => import('@/pages/platform/sms/Sms'), 'Sms'), handle: { title: 'screens.platform.sms' } satisfies RouteHandle },
      { path: 'broadcast', ...screen('screens.platform.broadcast', 'platform/broadcast.js') },
      { path: 'audit', lazy: page(() => import('@/pages/platform/audit/Audit'), 'Audit'), handle: { title: 'screens.platform.audit' } satisfies RouteHandle },
      { path: 'settings', lazy: page(() => import('@/pages/platform/settings/Settings'), 'Settings'), handle: { title: 'screens.platform.settings' } satisfies RouteHandle },
    ],
  },
  {
    path: '/center',
    element: (
      <RequireSession>
        <CenterLayout />
      </RequireSession>
    ),
    HydrateFallback: LoadingScreen,
    children: [
      // в прототипе кабинет открывается на профиле центра
      { index: true, element: <CabinetIndexRedirect /> },
      { path: 'dashboard', lazy: page(() => import('@/pages/center/dashboard/Dashboard'), 'Dashboard'), handle: { title: 'screens.center.dashboard' } satisfies RouteHandle },
      { path: 'profile', lazy: page(() => import('@/pages/center/profile/Profile'), 'Profile'), handle: { title: 'screens.center.profile' } satisfies RouteHandle },
      { path: 'users', lazy: page(() => import('@/pages/center/users/Users'), 'Users'), handle: { title: 'screens.center.users' } satisfies RouteHandle },
      { path: 'staff', lazy: page(() => import('@/pages/center/staff/Staff'), 'Staff'), handle: { title: 'screens.center.staff' } satisfies RouteHandle },
      { path: 'branches', lazy: page(() => import('@/pages/center/branches/Branches'), 'Branches'), handle: { title: 'screens.center.branches' } satisfies RouteHandle },
      { path: 'courses', lazy: page(() => import('@/pages/center/courses/Courses'), 'Courses'), handle: { title: 'screens.center.courses' } satisfies RouteHandle },
      { path: 'courses/:courseId', lazy: page(() => import('@/pages/center/courses/course/Course'), 'Course'), handle: { title: 'screens.center.course', parent: courses } satisfies RouteHandle },
      { path: 'groups', lazy: page(() => import('@/pages/center/groups/Groups'), 'Groups'), handle: { title: 'screens.center.groups' } satisfies RouteHandle },
      { path: 'groups/:groupId', lazy: page(() => import('@/pages/center/groups/group/Group'), 'Group'), handle: { title: 'screens.center.group', parent: groups } satisfies RouteHandle },
      { path: 'schedule', lazy: page(() => import('@/pages/center/schedule/Schedule'), 'Schedule'), handle: { title: 'screens.center.schedule' } satisfies RouteHandle },
      { path: 'rewards', ...screen('screens.center.rewards', 'cabinet/center-rewards.js') },
      { path: 'coin-rules', lazy: page(() => import('@/pages/center/coin-rules/CoinRules'), 'CoinRules'), handle: { title: 'screens.center.coinRules' } satisfies RouteHandle },
      { path: 'analytics', lazy: page(() => import('@/pages/center/analytics/Analytics'), 'Analytics'), handle: { title: 'screens.center.analytics' } satisfies RouteHandle },
      { path: 'cash', lazy: page(() => import('@/pages/center/cash/Cash'), 'Cash'), handle: { title: 'screens.center.cash' } satisfies RouteHandle },
      { path: 'charges', lazy: page(() => import('@/pages/center/charges/Charges'), 'Charges'), handle: { title: 'screens.center.charges' } satisfies RouteHandle },
      { path: 'discounts', lazy: page(() => import('@/pages/center/discounts/Discounts'), 'Discounts'), handle: { title: 'screens.center.discounts' } satisfies RouteHandle },
      { path: 'expenses', lazy: page(() => import('@/pages/center/expenses/Expenses'), 'Expenses'), handle: { title: 'screens.center.expenses' } satisfies RouteHandle },
      { path: 'salary', lazy: page(() => import('@/pages/center/salary/Salary'), 'Salary'), handle: { title: 'screens.center.salary' } satisfies RouteHandle },
      { path: 'acquiring', lazy: page(() => import('@/pages/center/acquiring/Acquiring'), 'Acquiring'), handle: { title: 'screens.center.acquiring' } satisfies RouteHandle },
      { path: 'nps', lazy: page(() => import('@/pages/center/nps/Nps'), 'Nps'), handle: { title: 'screens.center.nps' } satisfies RouteHandle },
      { path: 'inventory', lazy: page(() => import('@/pages/center/inventory/Inventory'), 'Inventory'), handle: { title: 'screens.center.inventory' } satisfies RouteHandle },
      { path: 'balance', lazy: page(() => import('@/pages/center/balance/Balance'), 'Balance'), handle: { title: 'screens.center.balance' } satisfies RouteHandle },
    ],
  },
  { path: '*', element: <NotFound /> },
]

export const createAppRouter = () => createBrowserRouter(routes)
