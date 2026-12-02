/* Маршруты. Адреса прототипа (#/centers, eduhub.html#/center-groups?center=1) заменены на обычные пути:
   /platform/… — кабинет платформы, /center/… — кабинет центра. Пока экран не перенесён, на его месте ScreenPlaceholder. */
import { createBrowserRouter, Navigate, type RouteObject } from 'react-router'
import { ScreenPlaceholder } from '@/components/ScreenPlaceholder'
import { Billing } from '@/pages/platform/billing/Billing'
import { Centers } from '@/pages/platform/centers/Centers'
import { Churn } from '@/pages/platform/churn/Churn'
import { Expiring } from '@/pages/platform/expiring/Expiring'
import { Limits } from '@/pages/platform/limits/Limits'
import { Course } from '@/pages/platform/marketplace/course/Course'
import { Marketplace } from '@/pages/platform/marketplace/Marketplace'
import { Moderation } from '@/pages/platform/moderation/Moderation'
import { Plans } from '@/pages/platform/plans/Plans'
import { Sms } from '@/pages/platform/sms/Sms'
import { Home } from '@/pages/platform/home/Home'
import { CabinetIndexRedirect, CenterLayout } from '@/layouts/center/CenterLayout'
import { PlatformLayout } from '@/layouts/platform/PlatformLayout'
import { Login } from '@/pages/auth/login/Login'
import { Register } from '@/pages/auth/register/Register'
import { Acquiring } from '@/pages/center/acquiring/Acquiring'
import { Analytics } from '@/pages/center/analytics/Analytics'
import { Cash } from '@/pages/center/cash/Cash'
import { Charges } from '@/pages/center/charges/Charges'
import { Discounts } from '@/pages/center/discounts/Discounts'
import { Expenses } from '@/pages/center/expenses/Expenses'
import { Inventory } from '@/pages/center/inventory/Inventory'
import { Nps } from '@/pages/center/nps/Nps'
import { Audit } from '@/pages/platform/audit/Audit'
import { CenterNew } from '@/pages/platform/centers/new/CenterNew'
import { CenterPeople } from '@/pages/platform/centers/people/CenterPeople'
import { Settings } from '@/pages/platform/settings/Settings'
import { Balance } from '@/pages/center/balance/Balance'
import { Branches } from '@/pages/center/branches/Branches'
import { CoinRules } from '@/pages/center/coin-rules/CoinRules'
import { Course as CenterCourse } from '@/pages/center/courses/course/Course'
import { Courses as CenterCourses } from '@/pages/center/courses/Courses'
import { Dashboard } from '@/pages/center/dashboard/Dashboard'
import { Group } from '@/pages/center/groups/group/Group'
import { Groups } from '@/pages/center/groups/Groups'
import { Profile } from '@/pages/center/profile/Profile'
import { Schedule } from '@/pages/center/schedule/Schedule'
import { Staff } from '@/pages/center/staff/Staff'
import { Users } from '@/pages/center/users/Users'
import { NotFound } from './NotFound'
import { RequireSession } from './RequireSession'
import type { RouteHandle, ScreenKey } from './route-handle'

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
    children: [
      { index: true, element: <Home />, handle: { title: 'screens.platform.home' } satisfies RouteHandle },
      { path: 'centers', element: <Centers />, handle: { title: 'screens.platform.centers' } satisfies RouteHandle },
      { path: 'centers/new', element: <CenterNew />, handle: { title: 'screens.platform.centerNew' } satisfies RouteHandle },
      { path: 'centers/:centerId/people', element: <CenterPeople />, handle: { title: 'screens.platform.centerPeople', parent: centers } satisfies RouteHandle },
      { path: 'moderation', element: <Moderation />, handle: { title: 'screens.platform.moderation' } satisfies RouteHandle },
      { path: 'expiring', element: <Expiring />, handle: { title: 'screens.platform.expiring' } satisfies RouteHandle },
      { path: 'churn', element: <Churn />, handle: { title: 'screens.platform.churn' } satisfies RouteHandle },
      { path: 'limits', element: <Limits />, handle: { title: 'screens.platform.limits' } satisfies RouteHandle },
      { path: 'plans', element: <Plans />, handle: { title: 'screens.platform.plans' } satisfies RouteHandle },
      { path: 'billing', element: <Billing />, handle: { title: 'screens.platform.billing' } satisfies RouteHandle },
      { path: 'marketplace', element: <Marketplace />, handle: { title: 'screens.platform.marketplace' } satisfies RouteHandle },
      { path: 'marketplace/courses/:courseId', element: <Course />, handle: { title: 'screens.platform.course', parent: marketplace } satisfies RouteHandle },
      { path: 'sms', element: <Sms />, handle: { title: 'screens.platform.sms' } satisfies RouteHandle },
      { path: 'broadcast', ...screen('screens.platform.broadcast', 'platform/broadcast.js') },
      { path: 'audit', element: <Audit />, handle: { title: 'screens.platform.audit' } satisfies RouteHandle },
      { path: 'settings', element: <Settings />, handle: { title: 'screens.platform.settings' } satisfies RouteHandle },
    ],
  },
  {
    path: '/center',
    element: (
      <RequireSession>
        <CenterLayout />
      </RequireSession>
    ),
    children: [
      // в прототипе кабинет открывается на профиле центра
      { index: true, element: <CabinetIndexRedirect /> },
      { path: 'dashboard', element: <Dashboard />, handle: { title: 'screens.center.dashboard' } satisfies RouteHandle },
      { path: 'profile', element: <Profile />, handle: { title: 'screens.center.profile' } satisfies RouteHandle },
      { path: 'users', element: <Users />, handle: { title: 'screens.center.users' } satisfies RouteHandle },
      { path: 'staff', element: <Staff />, handle: { title: 'screens.center.staff' } satisfies RouteHandle },
      { path: 'branches', element: <Branches />, handle: { title: 'screens.center.branches' } satisfies RouteHandle },
      { path: 'courses', element: <CenterCourses />, handle: { title: 'screens.center.courses' } satisfies RouteHandle },
      { path: 'courses/:courseId', element: <CenterCourse />, handle: { title: 'screens.center.course', parent: courses } satisfies RouteHandle },
      { path: 'groups', element: <Groups />, handle: { title: 'screens.center.groups' } satisfies RouteHandle },
      { path: 'groups/:groupId', element: <Group />, handle: { title: 'screens.center.group', parent: groups } satisfies RouteHandle },
      { path: 'schedule', element: <Schedule />, handle: { title: 'screens.center.schedule' } satisfies RouteHandle },
      { path: 'rewards', ...screen('screens.center.rewards', 'cabinet/center-rewards.js') },
      { path: 'coin-rules', element: <CoinRules />, handle: { title: 'screens.center.coinRules' } satisfies RouteHandle },
      { path: 'analytics', element: <Analytics />, handle: { title: 'screens.center.analytics' } satisfies RouteHandle },
      { path: 'cash', element: <Cash />, handle: { title: 'screens.center.cash' } satisfies RouteHandle },
      { path: 'charges', element: <Charges />, handle: { title: 'screens.center.charges' } satisfies RouteHandle },
      { path: 'discounts', element: <Discounts />, handle: { title: 'screens.center.discounts' } satisfies RouteHandle },
      { path: 'expenses', element: <Expenses />, handle: { title: 'screens.center.expenses' } satisfies RouteHandle },
      { path: 'acquiring', element: <Acquiring />, handle: { title: 'screens.center.acquiring' } satisfies RouteHandle },
      { path: 'nps', element: <Nps />, handle: { title: 'screens.center.nps' } satisfies RouteHandle },
      { path: 'inventory', element: <Inventory />, handle: { title: 'screens.center.inventory' } satisfies RouteHandle },
      { path: 'balance', element: <Balance />, handle: { title: 'screens.center.balance' } satisfies RouteHandle },
    ],
  },
  { path: '*', element: <NotFound /> },
]

export const createAppRouter = () => createBrowserRouter(routes)
