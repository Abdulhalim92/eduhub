/* Кабинет ученика (LRN-PRN-030): материалы и тесты — backend/internal/modules/student/dto.go. Ученик и центр берутся сервером из токена.
   Расписание, баллы и деньги — общие с родителем: pages/learner/types.ts. */

/** Тип материала программы курса (как у преподавателя); неизвестный тип с сервера показывается как «Материал». */
export type MaterialType = 'plan' | 'video' | 'pdf' | 'slides' | 'test' | 'homework' | 'practice' | 'audio' | 'link'

export interface ProgramMaterial {
  id: number
  type: MaterialType
  name: string
  size?: string
  /** У материала есть ссылка, конспект или файл (BR-065); содержимое — в GET /me/materials/:mid. */
  hasContent?: boolean
  /** Ученик уже открывал материал. */
  opened?: boolean
}

/** GET /me/materials/:mid — содержимое видимого материала; fileUrl — временная ссылка или null. */
export interface MaterialDetail {
  id: number
  type: MaterialType
  name: string
  url: string
  body: string
  fileName: string
  fileUrl: string | null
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

/** GET /me/materials: программа курса группы «модуль → урок → материал»: только открытые ученику материалы, без содержимого. */
export interface MaterialsResponse {
  course: string
  program: { modules?: ProgramModule[] | null }
}

/** Тест в списке: scorePct и submittedAt — если ученик уже сдавал. */
/** Попытки и проходной балл (BR-048): maxAttempts = 0 — без ограничений; passed = null — без проходного балла или без сдачи. */
export interface TestAttemptsInfo {
  attemptsUsed: number
  maxAttempts: number
  passPct: number | null
  passed: boolean | null
  deadline: string | null
}

/** GET /me/tests: questions — вопросов в попытке; scorePct — лучший результат. */
export interface TestListItem extends TestAttemptsInfo {
  id: number
  title: string
  questions: number
  scorePct?: number
  submittedAt?: string
}

/** Тип вопроса (BR-048): один вариант, несколько вариантов, короткий ответ текстом. */
export type QuestionType = 'single' | 'multi' | 'short'

export type StudentQuestion = { type: QuestionType; text: string; options?: string[] | null }

/** Попытка: её вопросы в порядке показа, без правильных ответов. */
export interface TestAttempt {
  id: number
  questions: StudentQuestion[]
}

/** GET /me/tests/:id — без правильных ответов. При случайном наборе (drawCount) questions = [], вопросы — в попытке. */
export interface TestDetail extends TestAttemptsInfo {
  id: number
  title: string
  questions: StudentQuestion[]
  scorePct?: number
  submittedAt?: string
  drawCount: number | null
  /** Незавершённая попытка или null. */
  attempt: TestAttempt | null
}

/** Ответ по вопросу: номер варианта, массив номеров, строка или null (не отвечен). */
export type SubmitAnswer = number | number[] | string | null

/** POST /me/tests/:id/submit {attemptId?, answers}: результат попытки и лучший результат. Сверх попыток и после срока — 409. */
export interface SubmitResult {
  testId: number
  correct: number
  total: number
  scorePct: number
  bestPct: number
  passed: boolean | null
  /** null — без ограничений. */
  attemptsLeft: number | null
}
