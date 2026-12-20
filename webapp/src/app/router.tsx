/* Маршруты по ролям (NFR-CLI-020): /student/… — ученик, /parent/… — родитель, /teacher/… — преподаватель.
   Раздел открывается только своей роли (RequireSession). Экраны, которые ещё не перенесены из мобильного приложения, — заглушка Soon. */
import { createBrowserRouter, type RouteObject } from 'react-router'
import { AppShell } from '@/layouts/AppShell'
import { Login } from '@/pages/auth/login/Login'
import { Cabinet } from '@/pages/common/Cabinet'
import { Soon } from '@/pages/common/Soon'
import { TeacherSoon } from '@/pages/common/TeacherSoon'
import { Home } from '@/pages/home/Home'
import { Notifications } from '@/pages/notifications/Notifications'
import { Profile } from '@/pages/profile/Profile'
import { Finance } from '@/pages/student/finance/Finance'
import { StudentHome } from '@/pages/student/home/StudentHome'
import { Study } from '@/pages/student/study/Study'
import { Tests } from '@/pages/student/tests/Tests'
import { TestTake } from '@/pages/student/tests/TestTake'
import { NAV, type AppRole } from './navigation'
import { NotFound } from './NotFound'
import { RequireSession, RoleHome } from './RequireSession'
import type { RouteHandle, ScreenKey } from './route-handle'

const handle = (title: ScreenKey) => ({ title }) satisfies RouteHandle

/** Раздел роли: каркас с её меню и экраны. notifications — в шапке колокольчик и экран уведомлений. */
const area = (role: AppRole, children: RouteObject[], notifications = false): RouteObject => ({
  path: `/${role}`,
  element: (
    <RequireSession role={role}>
      <AppShell nav={NAV[role]} notificationsTo={notifications ? `/${role}/notifications` : undefined} />
    </RequireSession>
  ),
  children: [...children, { path: 'profile', element: <Profile />, handle: handle('screens.profile') }],
})

export const routes: RouteObject[] = [
  { path: '/', element: <RoleHome /> },
  { path: '/login', element: <Login /> },
  {
    path: '/cabinet',
    element: (
      <RequireSession>
        <Cabinet />
      </RequireSession>
    ),
  },
  area(
    'student',
    [
      { index: true, element: <StudentHome />, handle: handle('screens.home') },
      { path: 'study', element: <Study />, handle: handle('screens.study') },
      { path: 'tests', element: <Tests />, handle: handle('screens.tests') },
      { path: 'tests/:id', element: <TestTake />, handle: handle('screens.test') },
      { path: 'finance', element: <Finance />, handle: handle('screens.finance') },
      { path: 'notifications', element: <Notifications />, handle: handle('screens.notifications') },
    ],
    true,
  ),
  area('parent', [
    { index: true, element: <Home role="parent" />, handle: handle('screens.home') },
    { path: 'children', element: <Soon />, handle: handle('screens.children') },
    { path: 'schedule', element: <Soon />, handle: handle('screens.schedule') },
    { path: 'finance', element: <Soon />, handle: handle('screens.finance') },
  ]),
  area('teacher', [
    { index: true, element: <TeacherSoon />, handle: handle('screens.today') },
    { path: 'groups', element: <TeacherSoon />, handle: handle('screens.groups') },
    { path: 'income', element: <TeacherSoon />, handle: handle('screens.income') },
  ]),
  { path: '*', element: <NotFound /> },
]

export const createAppRouter = () => createBrowserRouter(routes)
