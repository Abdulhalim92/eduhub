/* Маршруты по ролям (NFR-CLI-020): /student/… — ученик, /parent/… — родитель, /teacher/… — преподаватель.
   Раздел открывается только своей роли (RequireSession). */
import { createBrowserRouter, type RouteObject } from 'react-router'
import { AppShell } from '@/layouts/AppShell'
import { Login } from '@/pages/auth/login/Login'
import { Cabinet } from '@/pages/common/Cabinet'
import { Chats } from '@/pages/chats/Chats'
import { DialogView } from '@/pages/chats/DialogView'
import { HomeworkReview } from '@/pages/teacher/homework/HomeworkReview'
import { Income } from '@/pages/teacher/income/Income'
import { CourseView } from '@/pages/teacher/materials/CourseView'
import { Materials } from '@/pages/teacher/materials/Materials'
import { Children } from '@/pages/parent/children/Children'
import { ChildProfile } from '@/pages/parent/children/ChildProfile'
import { ParentFinance } from '@/pages/parent/finance/ParentFinance'
import { PaymentStatus } from '@/pages/parent/finance/PaymentStatus'
import { ParentRewards } from '@/pages/parent/rewards/ParentRewards'
import { StudentRewards } from '@/pages/student/rewards/StudentRewards'
import { ParentHome } from '@/pages/parent/home/ParentHome'
import { ParentSchedule } from '@/pages/parent/schedule/ParentSchedule'
import { Notifications } from '@/pages/notifications/Notifications'
import { Profile } from '@/pages/profile/Profile'
import { Finance } from '@/pages/student/finance/Finance'
import { StudentHome } from '@/pages/student/home/StudentHome'
import { Study } from '@/pages/student/study/Study'
import { Tests } from '@/pages/student/tests/Tests'
import { TestTake } from '@/pages/student/tests/TestTake'
import { GroupDetail } from '@/pages/teacher/groups/GroupDetail'
import { Groups } from '@/pages/teacher/groups/Groups'
import { StudentCard } from '@/pages/teacher/groups/StudentCard'
import { LessonJournal } from '@/pages/teacher/lesson/LessonJournal'
import { CourseQuiz } from '@/pages/teacher/materials/CourseQuiz'
import { TestBuilder } from '@/pages/teacher/tests/TestBuilder'
import { TestDetail } from '@/pages/teacher/tests/TestDetail'
import { Schedule } from '@/pages/teacher/schedule/Schedule'
import { Today } from '@/pages/teacher/today/Today'
import { NAV, profileByAvatar, type AppRole } from './navigation'
import { NotFound } from './NotFound'
import { RequireSession, RoleHome } from './RequireSession'
import type { RouteHandle, ScreenKey } from './route-handle'

const handle = (title: ScreenKey) => ({ title }) satisfies RouteHandle

/** Раздел роли: каркас с её меню и экраны; у каждой роли в шапке колокольчик и экран уведомлений. */
const area = (role: AppRole, children: RouteObject[]): RouteObject => ({
  path: `/${role}`,
  element: (
    <RequireSession role={role}>
      <AppShell
        nav={NAV[role]}
        notificationsTo={`/${role}/notifications`}
        calendarTo={role === 'teacher' ? '/teacher/schedule' : undefined}
        profileTo={profileByAvatar(role) ? `/${role}/profile` : undefined}
      />
    </RequireSession>
  ),
  children: [
    ...children,
    { path: 'notifications', element: <Notifications />, handle: handle('screens.notifications') },
    { path: 'profile', element: <Profile />, handle: handle('screens.profile') },
  ],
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
      { path: 'rewards', element: <StudentRewards />, handle: handle('screens.rewards') },
      { path: 'chats', element: <Chats base="/student/chats" />, handle: handle('screens.chats') },
      { path: 'chats/:did', element: <DialogView base="/student/chats" />, handle: handle('screens.dialog') },
    ],
  ),
  area('parent', [
    { index: true, element: <ParentHome />, handle: handle('screens.home') },
    { path: 'children', element: <Children />, handle: handle('screens.children') },
    { path: 'children/:sid/profile', element: <ChildProfile />, handle: handle('screens.childProfile') },
    { path: 'schedule', element: <ParentSchedule />, handle: handle('screens.schedule') },
    { path: 'finance', element: <ParentFinance />, handle: handle('screens.finance') },
    { path: 'finance/payments/:iid', element: <PaymentStatus />, handle: handle('screens.payment') },
    { path: 'rewards', element: <ParentRewards />, handle: handle('screens.rewards') },
    { path: 'chats', element: <Chats base="/parent/chats" />, handle: handle('screens.chats') },
    { path: 'chats/:did', element: <DialogView base="/parent/chats" />, handle: handle('screens.dialog') },
  ]),
  area('teacher', [
    { index: true, element: <Today />, handle: handle('screens.today') },
    { path: 'schedule', element: <Schedule />, handle: handle('screens.schedule') },
    { path: 'lessons/:id', element: <LessonJournal />, handle: handle('screens.lesson') },
    { path: 'groups', element: <Groups />, handle: handle('screens.groups') },
    { path: 'groups/:id', element: <GroupDetail />, handle: handle('screens.group') },
    { path: 'groups/:id/students/:sid', element: <StudentCard />, handle: handle('screens.student') },
    { path: 'groups/:gid/homeworks/:hid', element: <HomeworkReview />, handle: handle('screens.homework') },
    { path: 'tests/new', element: <TestBuilder />, handle: handle('screens.testNew') },
    { path: 'tests/:id', element: <TestDetail />, handle: handle('screens.test') },
    { path: 'materials', element: <Materials />, handle: handle('screens.materials') },
    { path: 'materials/courses/:id', element: <CourseView />, handle: handle('screens.course') },
    { path: 'materials/courses/:id/quiz/:matid', element: <CourseQuiz />, handle: handle('screens.courseQuiz') },
    { path: 'chats', element: <Chats base="/teacher/chats" />, handle: handle('screens.chats') },
    { path: 'chats/:did', element: <DialogView base="/teacher/chats" quick />, handle: handle('screens.dialog') },
    { path: 'income', element: <Income />, handle: handle('screens.income') },
  ]),
  { path: '*', element: <NotFound /> },
]

export const createAppRouter = () => createBrowserRouter(routes)
