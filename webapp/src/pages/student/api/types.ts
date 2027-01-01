/* Кабинет ученика (LRN-PRN-030): материалы и тесты — backend/internal/modules/student/dto.go. Ученик и центр берутся сервером из токена.
   Расписание, баллы и деньги — общие с родителем: pages/learner/types.ts. */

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

/** Тип вопроса (BR-048): один вариант, несколько вариантов, короткий ответ текстом. */
export type QuestionType = 'single' | 'multi' | 'short'

/** GET /me/tests/:id — без правильных ответов. У вопроса short вариантов нет. */
export interface TestDetail {
  id: number
  title: string
  questions: { type: QuestionType; text: string; options?: string[] | null }[]
  scorePct?: number
  submittedAt?: string
}

/** Ответ по вопросу: номер варианта, массив номеров, строка или null (не отвечен). */
export type SubmitAnswer = number | number[] | string | null

/** POST /me/tests/:id/submit {answers}. Попытка одна: повтор и сдача после срока — 409 CONFLICT. */
export interface SubmitResult {
  testId: number
  correct: number
  total: number
  scorePct: number
}
