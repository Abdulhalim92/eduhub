/* «Учёба» ученика (LRN-PRN-030): расписание на неделю с оценкой проведённых занятий (BR-051), домашние задания, истории уроков (LRN-TCH-060) и программа курса. Вкладка и неделя — в адресе
   (?tab=homework|stories|materials, ?week=YYYY-MM-DD). */
import { useTranslation } from 'react-i18next'
import { Segmented } from '@/global/components/Segmented'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { ScheduleWeek } from '@/pages/learner/components/ScheduleWeek'
import { useLessonRating } from '@/pages/learner/ratings/useLessonRating'
import { StoryFeed } from '@/pages/learner/stories/StoryFeed'
import { useMyRatingsQuery, useMyScheduleQuery, useMyStoriesQuery, useRateMutation, useReactStoryMutation } from '../api/studentApi'
import { StudentHomework } from '../homework/StudentHomework'
import { Materials } from './components/Materials'

const TABS = ['schedule', 'homework', 'stories', 'materials'] as const
type Tab = (typeof TABS)[number]

export function Study() {
  const { t } = useTranslation()
  const filters = useUrlFilters({ tab: 'schedule', week: '' }, { tab: TABS, week: v => /^\d{4}-\d{2}-\d{2}$/.test(v) })
  const tab = filters.values.tab as Tab

  return (
    <div className="flex flex-col gap-4">
      <Segmented<Tab>
        label={t('student.study.tabs')}
        value={tab}
        onChange={v => filters.set('tab', v)}
        options={[
          { value: 'schedule', label: t('student.study.schedule') },
          { value: 'homework', label: t('student.study.homework') },
          { value: 'stories', label: t('stories.tab') },
          { value: 'materials', label: t('student.study.materials') },
        ]}
      />
      {tab === 'schedule' && <MySchedule week={filters.values.week} onWeek={w => filters.set('week', w)} />}
      {tab === 'homework' && <StudentHomework />}
      {tab === 'stories' && <MyStories page={filters.page} onPage={filters.setPage} />}
      {tab === 'materials' && <Materials />}
    </div>
  )
}

/** Расписание ученика с оценкой проведённых занятий (BR-051). */
function MySchedule({ week, onWeek }: { week: string; onWeek: (w: string) => void }) {
  const ratings = useMyRatingsQuery()
  const [rate, state] = useRateMutation()
  const { rating, dialog } = useLessonRating(ratings.data, { rate: req => rate(req).unwrap(), busy: state.isLoading })
  return (
    <>
      <ScheduleWeek week={week} onWeek={onWeek} useSchedule={useMyScheduleQuery} rating={rating} />
      {dialog}
    </>
  )
}

/** Истории уроков группы ученика с реакциями (LRN-TCH-060). */
function MyStories({ page, onPage }: { page: number; onPage: (p: number) => void }) {
  const q = useMyStoriesQuery(page)
  const [react, state] = useReactStoryMutation()
  return (
    <StoryFeed
      q={q}
      page={page}
      onPage={onPage}
      action={{ react: (storyId, reaction) => react({ storyId, reaction }).unwrap(), busyId: state.isLoading ? (state.originalArgs?.storyId ?? null) : null }}
    />
  )
}
