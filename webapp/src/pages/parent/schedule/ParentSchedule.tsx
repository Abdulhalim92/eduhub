/* Расписание ребёнка на неделю с отметками посещаемости (LRN-PRN-020) и оценкой проведённых занятий (BR-051), его домашние задания и истории уроков (LRN-TCH-060). Вкладка и неделя — в адресе
   (?tab=homework|stories, ?week=YYYY-MM-DD). */
import { useTranslation } from 'react-i18next'
import { Segmented } from '@/global/components/Segmented'
import { useUrlFilters } from '@/global/hooks/use-url-filters'
import { ScheduleWeek } from '@/pages/learner/components/ScheduleWeek'
import { useLessonRating } from '@/pages/learner/ratings/useLessonRating'
import { StoryFeed } from '@/pages/learner/stories/StoryFeed'
import { useChildRateMutation, useChildRatingsQuery, useChildStoriesQuery, useParentReactStoryMutation } from '../api/parentApi'
import { ChildGate } from '../components/ChildGate'
import { ParentHomework } from '../homework/ParentHomework'
import { useCurrentChild } from '../lib/child'
import { useChildSchedule } from '../lib/hooks'

const TABS = ['schedule', 'homework', 'stories'] as const
type Tab = (typeof TABS)[number]

export function ParentSchedule() {
  const { t } = useTranslation()
  const filters = useUrlFilters({ tab: 'schedule', week: '' }, { tab: TABS, week: v => /^\d{4}-\d{2}-\d{2}$/.test(v) })
  const tab = filters.values.tab as Tab
  return (
    <ChildGate>
      <div className="flex flex-col gap-4">
        <Segmented<Tab>
          label={t('parent.scheduleTabs')}
          value={tab}
          onChange={v => filters.set('tab', v)}
          options={[
            { value: 'schedule', label: t('student.study.schedule') },
            { value: 'homework', label: t('student.study.homework') },
            { value: 'stories', label: t('stories.tab') },
          ]}
        />
        {tab === 'schedule' && <ChildWeek week={filters.values.week} onWeek={w => filters.set('week', w)} />}
        {tab === 'homework' && <ParentHomework />}
        {tab === 'stories' && <ChildStories page={filters.page} onPage={filters.setPage} />}
      </div>
    </ChildGate>
  )
}

/** Расписание ребёнка с оценкой проведённых занятий родителем (BR-051). */
function ChildWeek({ week, onWeek }: { week: string; onWeek: (w: string) => void }) {
  const { t } = useTranslation()
  const sid = useCurrentChild().studentId
  const ratings = useChildRatingsQuery(sid)
  const [rate, state] = useChildRateMutation()
  const { rating, dialog } = useLessonRating(ratings.data, { rate: req => rate({ sid, ...req }).unwrap(), busy: state.isLoading })
  return (
    <>
      <ScheduleWeek week={week} onWeek={onWeek} useSchedule={useChildSchedule} noGroupText={t('parent.noGroupSchedule')} rating={rating} />
      {dialog}
    </>
  )
}

/** Истории уроков группы ребёнка с реакциями родителя (LRN-TCH-060). */
function ChildStories({ page, onPage }: { page: number; onPage: (p: number) => void }) {
  const sid = useCurrentChild().studentId
  const q = useChildStoriesQuery({ sid, page })
  const [react, state] = useParentReactStoryMutation()
  return (
    <StoryFeed
      q={q}
      page={page}
      onPage={onPage}
      action={{ react: (storyId, reaction) => react({ storyId, reaction }).unwrap(), busyId: state.isLoading ? (state.originalArgs?.storyId ?? null) : null }}
    />
  )
}
