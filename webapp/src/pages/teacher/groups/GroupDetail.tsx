/* Группа преподавателя: шапка (курс, расписание, филиал, ученики) и вкладки «Состав», «Занятия», «Баллы», «Тесты», «ДЗ»,
   «Достижения». Вкладка хранится в адресе (?tab=), чтобы «назад» из теста или занятия возвращал на неё. */
import { ChevronLeft } from 'lucide-react'
import { useTranslation } from 'react-i18next'
import { Link, useParams, useSearchParams } from 'react-router'
import { isApiError } from '@/api/errors'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { useDates } from '@/lib/dates'
import { useTeacherGroupQuery } from '../api/teacherApi'
import { scheduleLabel } from '../lib/weekdays'
import { AchievementsTab } from './components/AchievementsTab'
import { GroupCourse } from './components/GroupCourse'
import { HomeworkTab } from './components/HomeworkTab'
import { LessonsTab } from './components/LessonsTab'
import { PointsTab } from './components/PointsTab'
import { RosterTab } from './components/RosterTab'
import { TestsTab } from './components/TestsTab'

const TABS = ['roster', 'lessons', 'points', 'tests', 'homework', 'achievements'] as const
type Tab = (typeof TABS)[number]

export function GroupDetail() {
  const { t } = useTranslation()
  const dates = useDates()
  const id = Number(useParams().id)
  const [params, setParams] = useSearchParams()
  const tab: Tab = (TABS as readonly string[]).includes(params.get('tab') ?? '') ? (params.get('tab') as Tab) : 'roster'
  const group = useTeacherGroupQuery(id, { skip: !Number.isFinite(id) })

  const back = (
    <Link to="/teacher/groups" className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline">
      <ChevronLeft className="size-4" aria-hidden />
      {t('teacher.groups.back')}
    </Link>
  )

  if (group.error && !group.data)
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel>
          {isApiError(group.error) && (group.error.code === 'NOT_FOUND' || group.error.code === 'FORBIDDEN') ? (
            <p className="py-10 text-center text-sm text-slate-500">{t('teacher.groups.notAvailable')}</p>
          ) : (
            <QueryError error={group.error} onRetry={() => group.refetch()} />
          )}
        </Panel>
      </div>
    )
  if (!group.data)
    return (
      <div className="flex flex-col gap-4" aria-busy>
        {back}
        <div className="h-32 animate-pulse rounded-2xl bg-white/70" />
        <div className="h-64 animate-pulse rounded-2xl bg-white/70" />
      </div>
    )

  const g = group.data
  const students = g.students ?? []
  return (
    <div className="flex flex-col gap-4">
      {back}
      <Panel className="p-4 sm:p-5">
        <h1 className="text-lg font-extrabold text-heading">{g.name}</h1>
        <p className="mt-0.5 text-xs text-slate-600">{g.courseTitle || g.course || t('teacher.groups.noCourse')}</p>
        <p className="mt-2 text-[11px] text-slate-500">
          {scheduleLabel(dates, g.days, g.startTime)} · {g.branch} · {t('teacher.day.students', { count: g.members })}
        </p>
        <GroupCourse group={g} />
      </Panel>
      <div className="-mx-1 overflow-x-auto px-1 [scrollbar-width:none]">
        <Segmented
          label={t('teacher.groups.tabsLabel')}
          value={tab}
          options={TABS.map(v => ({ value: v, label: t(`teacher.groups.tabs.${v}`) }))}
          onChange={v => setParams(p => ({ ...Object.fromEntries(p), tab: v }), { replace: true })}
        />
      </div>
      {tab === 'roster' && <RosterTab students={students} />}
      {tab === 'lessons' && <LessonsTab groupId={g.id} />}
      {tab === 'points' && <PointsTab groupId={g.id} students={students} />}
      {tab === 'tests' && <TestsTab groupId={g.id} members={g.members} />}
      {tab === 'homework' && <HomeworkTab groupId={g.id} />}
      {tab === 'achievements' && <AchievementsTab groupId={g.id} />}
    </div>
  )
}
