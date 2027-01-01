/* Ученик и родитель: расписание, баллы, начисления и квитанции. Ответы ученика (/me/…) и родителя по ребёнку (/me/children/{sid}/…)
   одинаковы — backend/internal/modules/student/dto.go, cashier/dto.go. Деньги — сомони числом с двумя знаками (BR-027);
   складывать — в дирамах (lib/money.ts). */

/** Группа ученика. schedule — дни недели через запятую, 0 — понедельник … 6 — воскресенье. */
export interface GroupSummary {
  id: number
  name: string
  course: string
  /** Прикреплённый курс группы (BR-042): по нему оценивают курс; null — курса нет. */
  courseId: number | null
  /** Название прикреплённого курса; пусто — курса нет. */
  courseTitle: string
  branch: string
  schedule: string
  startTime: string
  durationMin: number
  teacher: string
}

/** Занятие в расписании: planned — запланировано, conducted — проведено. */
export interface LessonSlot {
  date: string
  weekday: number
  startTime: string
  status: 'planned' | 'conducted' | string
  lessonId: number | null
  adHoc: boolean
  stored: boolean
  /** Отметка ученика по проведённому занятию; null — не отмечен. */
  attendance?: AttendanceStatus | null
  /** Тема начатого занятия. */
  topic?: string | null
  /** Перенос: исходная дата «YYYY-MM-DD». */
  movedFrom?: string | null
}

export type AttendanceStatus = 'present' | 'late' | 'absent' | 'excused'

/** GET /me/schedule?from&to. group — null, если ученик не прикреплён к группе. */
export interface ScheduleResponse {
  group: GroupSummary | null
  lessons: { groupId: number; from: string; to: string; slots: LessonSlot[] | null }
}

export interface Achievement {
  /** grant — начисление, spend — оплата баллами или обмен, burn — сгорание по сроку. */
  kind: 'grant' | 'spend' | 'burn' | string
  amount: number
  reason: string
  at: string
}

/** GET /me/points */
export interface PointsResponse {
  balance: number
  achievements: Achievement[] | null
}

/** Способ оплаты: cash — наличные, card — карта, acq — онлайн-оплата центра, points — баллы. */
export interface Receipt {
  id: number
  receiptNo: string
  purpose: string
  amount: number
  discount: number
  final: number
  method: string
  lessons: number
  status: 'paid' | 'refunded' | string
  createdAt: string
  refundedAt?: string
}

/** GET /me/finance */
export interface FinanceResponse {
  coin: number
  lessonsPaid: number
  receipts: Receipt[] | null
}

/** Начисление за месяц: outstanding — остаток долга, overdue — просрочено. */
export interface Charge {
  id: number
  groupId: number
  groupName?: string
  period: string
  base: number
  discount: number
  total: number
  paid: number
  outstanding: number
  overdue: boolean
  source: string
  note: string
  /** Курс обмена: сколько баллов за 1 сомони (только в выдаче ученика и родителя). */
  coinRate?: number
  /** Сколько баллов можно применить к этому начислению сейчас; нет поля — оплата баллами недоступна. */
  maxPoints?: number
}

/** POST /me/charges/pay-points. Правила (кратность курсу, не больше долга и 50% месяца) проверяет сервер — ошибки в fields.points. */
export interface PayPointsRequest {
  groupId: number
  period: string
  points: number
}
