/* Оценка занятий из расписания (BR-051): подключает к ScheduleWeek звёзды по выставленным оценкам и диалог оценки.
   Пока список оценок не загружен, кнопок нет: иначе можно открыть диалог по уже оценённому занятию. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { parseDay, useDates } from '@/lib/dates'
import type { LessonRating } from '../components/ScheduleWeek'
import { RateDialog } from './RateDialog'
import { ratingOf, type RateAction, type RateTarget, type Rating } from './types'

export function useLessonRating(ratings: Rating[] | undefined, action: RateAction) {
  const { t } = useTranslation()
  const dates = useDates()
  const [target, setTarget] = useState<RateTarget | null>(null)
  const rating: LessonRating | undefined = ratings && {
    stars: id => ratingOf(ratings, 'lesson', id)?.stars,
    onRate: (slot, id) => setTarget({ kind: 'lesson', id, title: t('ratings.lessonTitle', { date: dates.weekdayDay(parseDay(slot.date)), time: slot.startTime }) }),
  }
  const dialog = target && <RateDialog target={target} action={action} onClose={() => setTarget(null)} />
  return { rating, dialog }
}
