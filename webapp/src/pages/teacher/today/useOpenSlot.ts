/* Действие со строкой расписания: открыть журнал сохранённого занятия или «Начать урок».
   Сегодняшний слот без занятия начинается через слот группы (сервер создаёт занятие), сохранённое — через само занятие;
   после ответа сервера открывается журнал. Будущий слот без занятия начать нельзя (сервер принимает только сегодняшнюю дату).
   Слот замены (CTR-SCH-020) сначала открывает «Подробнее о замене» (details), действие слота — из этого окна (openNow). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { useStartLessonMutation, useStartSlotMutation } from '../api/teacherApi'
import type { ScheduleItem } from '../api/types'
import { dushanbeToday } from '../lib/time'

export type SlotAction = 'journal' | 'start' | 'none'

export const slotAction = (s: ScheduleItem, today = dushanbeToday()): SlotAction => {
  if (s.status === 'conducted' || s.startedAt) return s.lessonId ? 'journal' : 'none'
  if (s.date === today) return 'start'
  return s.lessonId ? 'journal' : 'none'
}

export function useOpenSlot() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const [startLesson] = useStartLessonMutation()
  const [startSlot] = useStartSlotMutation()
  // ключ слота, который сейчас начинается: кнопка этой строки заблокирована, повторное нажатие не уходит
  const [busy, setBusy] = useState<string | null>(null)
  const [details, setDetails] = useState<ScheduleItem | null>(null)

  const open = async (s: ScheduleItem) => {
    const action = slotAction(s)
    if (action === 'journal' && s.lessonId) return navigate(`/teacher/lessons/${s.lessonId}`)
    if (action !== 'start' || busy) return
    setBusy(slotKey(s))
    try {
      const lesson = s.lessonId ? await startLesson(s.lessonId).unwrap() : await startSlot({ groupId: s.groupId, date: s.date }).unwrap()
      navigate(`/teacher/lessons/${lesson.id}`)
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    } finally {
      setBusy(null)
    }
  }

  const request = (s: ScheduleItem) => (s.substitute ? setDetails(s) : open(s))

  return { open: request, openNow: open, busy, details, showDetails: setDetails, closeDetails: () => setDetails(null) }
}

export const slotKey = (s: ScheduleItem) => `${s.groupId}|${s.date}|${s.startTime}`
