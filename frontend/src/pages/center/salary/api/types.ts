/* «Зарплата сотрудников» (CTR-PAY). Ответы сервера — backend/internal/modules/cashier (salary.go, hook.go, dto.go). Суммы — целые сомони. */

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

/** Ручная запись зарплаты (CTR-PAY-030): премия прибавляется к итогу, аванс и штраф вычитаются. */
export type SalaryEntryKind = 'advance' | 'fine' | 'bonus'

export interface SalaryEntry {
  id: number
  teacherId: number
  kind: SalaryEntryKind
  amount: number
  reason: string
  /** Месяц ведомости «YYYY-MM». */
  period: string
  createdAt: string
}

export interface SalaryEntryInput {
  teacherId: number
  kind: SalaryEntryKind
  amount: number
  period: string
  reason: string
}

/** Отметка выплаты за месяц: сумму считает сервер (начислено + премии − авансы − штрафы); повтор за тот же месяц отклоняется. */
export interface SalaryPayout {
  id: number
  teacherId: number
  period: string
  amount: number
  paidAt: string
}
