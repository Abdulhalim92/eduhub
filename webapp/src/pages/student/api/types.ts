/* Кабинет ученика (LRN-PRN-030, LRN-PRN-040): ответы сервера — backend/internal/modules/student/dto.go, cashier/dto.go, nps/dto.go.
   Ученик и центр берутся сервером из токена. Деньги — целые сомони. */

/** Группа ученика. schedule — дни недели через запятую, 0 — понедельник … 6 — воскресенье. */
export interface GroupSummary {
  id: number
  name: string
  course: string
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
}

/** GET /me/schedule?from&to. group — null, если ученик не прикреплён к группе. */
export interface ScheduleResponse {
  group: GroupSummary | null
  lessons: { groupId: number; from: string; to: string; slots: LessonSlot[] | null }
}

export type MaterialType = 'plan' | 'video' | 'pdf' | 'slides' | 'test' | string

export interface ProgramMaterial {
  id: number
  type: MaterialType
  name: string
  size?: string
}

export interface ProgramLesson {
  id: number
  title: string
  materials?: ProgramMaterial[] | null
}

export interface ProgramModule {
  id: number
  title: string
  lessons?: ProgramLesson[] | null
}

/** GET /me/materials: программа курса группы «модуль → урок → материал» (просмотр, без скачивания). */
export interface MaterialsResponse {
  course: string
  program: { modules?: ProgramModule[] | null }
}

/** Тест в списке: scorePct и submittedAt — если ученик уже сдавал. */
export interface TestListItem {
  id: number
  title: string
  questions: number
  scorePct?: number
  submittedAt?: string
}

/** GET /me/tests/:id — без правильных ответов. */
export interface TestDetail {
  id: number
  title: string
  questions: { text: string; options: string[] }[]
  scorePct?: number
  submittedAt?: string
}

/** POST /me/tests/:id/submit: answers — номер выбранного варианта по каждому вопросу. Пересдача заменяет прежний результат. */
export interface SubmitResult {
  testId: number
  correct: number
  total: number
  scorePct: number
}

export interface Achievement {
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
}

/** POST /me/charges/pay-points. Правила (кратность курсу, не больше долга и 50% месяца) проверяет сервер — ошибки в fields.points. */
export interface PayPointsRequest {
  groupId: number
  period: string
  points: number
}

/** POST /me/nps: ежемесячная оценка — одна за месяц (повтор — CONFLICT). */
export interface NpsRequest {
  kind: 'monthly' | 'trial'
  stars: number
  comment: string
}
