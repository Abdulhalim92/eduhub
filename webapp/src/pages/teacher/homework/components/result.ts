/* Подпись результата сдачи: «4 из 5» по шкале, с которой поставлена оценка (BR-057), или «Сдал» / «Не сдал». */
import type { TFunction } from 'i18next'
import type { HomeworkSubmission } from '../../api/types'

export function resultText(t: TFunction, s: HomeworkSubmission): string {
  if (s.grade !== null) return s.gradeScale ? t('teacher.homework.gradeOf', { grade: s.grade, scale: s.gradeScale }) : String(s.grade)
  if (s.passed !== null) return s.passed ? t('teacher.homework.passed') : t('teacher.homework.failed')
  return ''
}
