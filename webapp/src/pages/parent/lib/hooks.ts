/* Запросы по выбранному ребёнку — хуки с той же формой, что у ученика, для общих экранов pages/learner. */
import { useChildScheduleQuery } from '../api/parentApi'
import { useCurrentChild } from './child'

export const useChildSchedule = (range: { from: string; to: string }) => useChildScheduleQuery({ sid: useCurrentChild().studentId, ...range })
