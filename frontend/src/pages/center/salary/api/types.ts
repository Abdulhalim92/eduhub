/* «Зарплата сотрудников» (CTR-PAY). Ответы сервера — backend/internal/modules/cashier (salary.go, hook.go). Суммы — целые сомони. */

/** fixed — ставка за занятие; perhead — ставка за каждого присутствовавшего; revshare — процент от цены урока × присутствовавшие. */
export type SchemeType = 'fixed' | 'perhead' | 'revshare'

export interface SalaryScheme {
  id: number
  teacherId: number
  /** Нет — схема преподавателя по умолчанию; есть — схема для этой группы. */
  groupId?: number
  type: SchemeType
  rate: number
  percent: number
  lessonPrice: number
}

export interface SchemeInput {
  teacherId: number
  groupId: number | null
  type: SchemeType
  rate: number
  percent: number
  lessonPrice: number
}

/** Начисление создаётся сервером, когда занятие проведено. */
export interface SalaryAccrual {
  id: number
  teacherId: number
  lessonId: number
  amount: number
  schemeType: SchemeType
  /** Расчёт текстом, например «за присутствовавших: 8». */
  detail: string
  at: string
}

export interface Teacher {
  id: number
  name: string
  active: boolean
}
