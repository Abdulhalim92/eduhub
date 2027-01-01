/* Достижения месяца (BR-052): порядок видов и подпись значения — общие для преподавателя, ученика и родителя. */

/** Порядок видов — как у расчёта на сервере. */
export const KIND_ORDER = ['best_grade', 'best_tests', 'best_exams', 'no_absences', 'best_homework'] as const

export const rankOf = (kind: string) => {
  const i = (KIND_ORDER as readonly string[]).indexOf(kind)
  return i < 0 ? KIND_ORDER.length : i
}

export type ValueLabel = { key: 'grade' | 'percent' | 'marks'; value: string } | null

/** Значение по виду: средний балл (шкала центра, до 2 знаков), процент (целый), число отметок без пропусков. */
export function valueLabel(kind: string, value: number, locale: string): ValueLabel {
  if (!Number.isFinite(value)) return null
  if (kind === 'best_grade') return { key: 'grade', value: value.toLocaleString(locale, { maximumFractionDigits: 2 }) }
  if (kind === 'best_tests' || kind === 'best_exams' || kind === 'best_homework') return { key: 'percent', value: String(Math.round(value)) }
  if (kind === 'no_absences') return { key: 'marks', value: String(Math.round(value)) }
  return null
}
