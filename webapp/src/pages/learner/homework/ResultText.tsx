/* Результат задания: «4 из 5» по шкале, с которой поставлена оценка (BR-057), или «Сдал» / «Не сдал». */
import { useTranslation } from 'react-i18next'
import { resultOf } from './lib'
import type { LearnerHomework } from './types'

export function ResultText({ h, className }: { h: LearnerHomework; className?: string }) {
  const { t } = useTranslation()
  const r = resultOf(h)
  if (!r) return null
  const text = r.kind === 'grade' ? (r.scale ? t('homework.gradeOf', { grade: r.grade, scale: r.scale }) : String(r.grade)) : r.passed ? t('homework.passed') : t('homework.failed')
  return <span className={className}>{text}</span>
}
