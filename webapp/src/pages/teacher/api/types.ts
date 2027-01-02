/* Кабинет преподавателя (LRN-TCH-010, LRN-TCH-020): ответы сервера — backend/internal/modules/journal/dto.go, teacher/handler.go,
   cashier (начисления зарплаты). Преподаватель и центр берутся сервером из токена; чужое занятие или группа — NOT_FOUND.
   Даты занятий — «YYYY-MM-DD» и «HH:MM» по времени Душанбе; моменты (startedAt и др.) — ISO в UTC. Деньги — сомони с двумя знаками. */
import type { SubmissionFile } from '@/pages/learner/homework/types'

export type LessonStatus = 'planned' | 'conducted'
export type AttendanceStatus = 'present' | 'late' | 'absent' | 'excused'

/** Строка расписания: сохранённое занятие (lessonId) или слот расписания группы, по которому занятия ещё нет (lessonId: null). */
export interface ScheduleItem {
  groupId: number
  groupName: string
  date: string
  /** 0 — понедельник … 6 — воскресенье. */
  weekday: number
  startTime: string
  durationMin: number
  status: LessonStatus
  lessonId: number | null
  adHoc: boolean
  startedAt: string | null
  /** Слот перенесён с этой даты (исключение расписания). */
  movedFrom?: string | null
  /** Названия филиала и аудитории группы ("" — не заданы). */
  branch: string
  room: string
  /** Занятие чужой группы (замена, CTR-SCH-020); mainTeacher — основной преподаватель группы. */
  substitute: boolean
  mainTeacher: string
}

export interface Lesson {
  id: number
  groupId: number
  teacherId: number | null
  date: string
  startTime: string
  durationMin: number
  status: LessonStatus
  adHoc: boolean
  startedAt: string | null
  conductedAt: string | null
  actualDurationMin: number | null
  /** Принимает ли журнал отметки сейчас (BR-046): от «Начать урок» до часа после «Закончить урок». Считает сервер. */
  editable: boolean
  /** До какого момента журнал открыт; только у завершённого занятия. */
  editableUntil: string | null
  /** Тема (BR-059); "" — не указана. */
  topic: string
  /** Урок программы курса группы, из которого взята тема; null — свой текст. */
  courseItemId: number | null
}

/** Отметка ученика. Не отмеченный ученик приходит со статусом absent. */
export interface AttendanceRow {
  studentId: number
  name: string
  status: AttendanceStatus
  lateMin: number
  grade: number | null
  /** Шкала, по которой поставлена оценка (BR-057); null — оценки нет или поставлена до шкал. */
  gradeScale: number | null
  /** Теги поведения через запятую. */
  tags: string
  /** Свой текст комментария, до 500 знаков (BR-063). */
  comment: string
}

export interface LessonDetail {
  lesson: Lesson
  students: AttendanceRow[]
  /** Текущая шкала оценок центра: 5 или 100 (BR-057). Новые оценки — от 0 до неё. */
  gradeScale: number
}

/** PUT …/attendance: отметки одним запросом; lateMin — только для late (≥ 1). */
export interface AttendanceEntry {
  studentId: number
  status: AttendanceStatus
  lateMin: number
  grade: number | null
  tags: string
  /** Свой текст комментария, до 500 знаков: родитель получит уведомление (BR-063). */
  comment: string
}

export interface TopicRequest {
  topic: string
  courseItemId: number | null
}

export interface TeacherGroup {
  id: number
  name: string
  course: string
  courseId: number | null
  courseTitle: string
  branch: string
  status: string
  /** Дни недели, 0 — понедельник. */
  days: number[]
  startTime: string
  durationMin: number
  members: number
}

/** Ученик в составе своей группы: показатели по журналу группы (LRN-TCH-070, BR-062); null — нет отметок или оценок. */
export type RosterStudent = { id: number; name: string; status: string; attendancePct: number | null; avgGradePct: number | null; points: number }

export interface TeacherGroupDetail extends TeacherGroup {
  students: RosterStudent[]
  /** Посещаемость группы по всем отметкам проведённых занятий; null — отметок нет. */
  attendancePct: number | null
}

/** Отметка ученика в проведённом занятии (карточка ученика). */
export type StudentLessonMark = { lessonId: number; date: string; startTime: string; status: AttendanceStatus; lateMin: number; grade: number | null; gradeScale: number | null; tags: string; comment: string }
/** Родитель ученика для «Написать родителю»: только со своим входом, без телефона (BR-049). */
export type StudentParent = { accountId: number; name: string; relation: string }

/** Карточка ученика своей группы (LRN-TCH-070): без телефонов, долгов, платежей, баланса баллов и фото (BR-062). */
export type TeacherStudentCard = {
  id: number
  name: string
  status: string
  groupId: number
  attendancePct: number | null
  absences: number
  avgGradePct: number | null
  points: number
  lastLessons: StudentLessonMark[] | null
  parents: StudentParent[] | null
}

/** Начисление баллов в истории бюджета группы (преподавателем или администратором). */
export type PointGrant = { id: number; studentId: number; studentName: string; amount: number; reason: string; lessonId: number | null; at: string }
export type PointGrantsPage = { items: PointGrant[] | null; total: number; page: number; pageSize: number }

/** Тип материала программы (LRN-TCH-030): только структура — тип, название, условный размер; файлов и версий нет. */
export type MaterialType = 'plan' | 'video' | 'pdf' | 'slides' | 'test' | 'homework' | 'practice' | 'audio' | 'link'
/** Материал программы: url, body, fileId/fileName — содержимое (BR-065), у материала без содержимого полей нет. */
export type CourseMaterial = { id: number; type: MaterialType; name: string; size: string; url?: string; body?: string; fileId?: number; fileName?: string; quiz?: CourseQuiz }

/** Банк теста курса (BR-066): 1–100 вопросов; drawCount — случайные N на попытку, null — все вопросы. */
export type CourseQuiz = { questions: Question[]; drawCount: number | null }

/** Видимость материала в группе (BR-065): нет настройки — «Опубликован» без даты. */
export type MaterialStatus = 'published' | 'draft'
export type GroupMaterialRow = {
  id: number
  type: MaterialType
  name: string
  status: MaterialStatus
  openAt: string | null
  visibleNow: boolean
  hasContent: boolean
  opened: number
  students: number
}
export type GroupMaterialLesson = { id: number; title: string; materials: GroupMaterialRow[] }
export type GroupMaterialModule = { id: number; title: string; lessons: GroupMaterialLesson[] }
/** GET /me/teacher/groups/:id/materials — программа прикреплённого курса; course = null — курс не прикреплён. */
export type GroupMaterials = { course: { id: number; title: string } | null; modules: GroupMaterialModule[] }
/** GET /me/teacher/groups/:id/materials/:mid — содержимое, видимость и «Кто открыл» (openedAt = null — не открывал). */
export type GroupMaterialDetail = {
  id: number
  type: MaterialType
  name: string
  url: string
  body: string
  fileName: string
  fileUrl: string | null
  lesson: string
  status: MaterialStatus
  openAt: string | null
  visibleNow: boolean
  views: { studentId: number; name: string; openedAt: string | null }[]
}
export type VisibilityRequest = { status: MaterialStatus; openAt: string | null }
export type CourseLesson = { id: number; title: string; materials: CourseMaterial[] | null }
export type CourseModule = { id: number; title: string; lessons: CourseLesson[] | null }

/** Программа курса (GET /courses/:id → content): модули → уроки → материалы; урок — пункт для темы занятия. */
export interface CourseContent {
  modules: CourseModule[] | null
}

/** Курс в списках «Мои курсы» и «Каталог центра». cover — предподписанная ссылка на обложку или путь ресурса кабинета. */
export interface CourseCard {
  id: number
  title: string
  direction: string
  description: string
  status: string
  ownerCenterId: number | null
  lessons: number
  tests: number
  cover: string
}

/** Страница курса: kind personal — личный курс преподавателя, center — курс каталога центра (только просмотр). */
export interface CourseResponse {
  course: CourseCard
  content: CourseContent | null
  canEdit: boolean
  kind: 'personal' | 'center' | 'own' | 'purchased' | 'platform'
}

export type CourseFieldsRequest = { title: string; direction: string; description: string }
export type AttachCourseRequest = { courseId: number; copyHomework: boolean }
export type AddMaterialRequest = { lessonId: number; type: MaterialType; name: string; questions?: number }

export interface SalaryAccrual {
  id: number
  lessonId: number | null
  amount: number
  schemeType: string
  detail: string
  at: string
  /** Занятие начисления (CTR-PAY-010): группа, курс, филиал ("" — не задан), дата; substitution — урок на замене. */
  groupId: number
  groupName: string
  course: string
  branch: string
  lessonDate: string
  substitution: boolean
}

/** Своя схема выплат (только просмотр): groupId null — по умолчанию. Суммы — сомони. */
export interface TeacherScheme {
  id: number
  groupId: number | null
  groupName: string
  type: 'fixed' | 'perhead' | 'revshare'
  rate: number
  percent: number
  lessonPrice: number
}

/** Прогноз текущего месяца (BR-064): оценка, не гарантия. Суммы — сомони. */
export interface SalaryForecast {
  period: string
  accrued: number
  conductedLessons: number
  plannedLessons: number
  planned: number
  unpricedLessons: number
  attendancePct: number
  total: number
}

export interface SalaryAccrualsResponse {
  period: string
  accruals: SalaryAccrual[] | null
  /** Ручные записи центра за месяц: аванс и штраф уменьшают выплату, премия увеличивает. */
  entries?: SalaryEntry[] | null
  /** Итог месяца к выплате — считает сервер. */
  net: number
}

/* ── W2: группы, баллы, тесты ─────────────────────────────────────────── */

/** Слот расписания группы за период: stored — занятие сохранено (есть lessonId). */
export type GroupSlot = {
  date: string
  weekday: number
  startTime: string
  status: LessonStatus
  lessonId: number | null
  adHoc: boolean
  stored: boolean
  movedFrom: string | null
}

export type GroupLessonsResponse = { groupId: number; from: string; to: string; slots: GroupSlot[] | null }

/** Бюджет баллов группы на период (неделя или месяц); period '' — бюджет не задан центром. */
export type PointBudget = { groupId: number; period: '' | 'week' | 'month'; amount: number; spent: number; remaining: number }

export type GrantPointsRequest = { studentId: number; amount: number; reason: string; lessonId?: number | null }
export type GrantPointsResult = { studentId: number; coin: number; remaining: number }

/** Вопрос теста (BR-048): только автопроверка — один вариант, несколько вариантов, короткий ответ. */
export type QuestionType = 'single' | 'multi' | 'short'
export type Question = {
  type: QuestionType
  text: string
  options?: string[] | null
  correct: number
  correctMulti?: number[] | null
  answers?: string[] | null
}

export type TeacherTest = {
  id: number
  groupId: number | null
  lessonId: number | null
  title: string
  isExam: boolean
  deadline: string | null
  questions: Question[] | null
} & TestSettings & {
  /** Случайные N вопросов на попытку (BR-066); null — все. */
  drawCount: number | null
  /** Выдан из теста курса (BR-066): копия банка, правки курса его не меняют. */
  sourceCourseId: number | null
  sourceMaterialId: number | null
}

/** Настройки выдачи (BR-048): дата открытия YYYY-MM-DD (Душанбе), попытки 1/2/3/5 или 0 — без ограничений, проходной балл. */
export type TestSettings = { opensAt: string | null; maxAttempts: number; passPct: number | null }

/** Тест в списке группы: число сдач и средний результат. */
export type TeacherTestItem = TeacherTest & { submitted: number; avgPct: number }

/** Строка результатов: весь состав группы; scorePct и submittedAt — null, если ученик ещё не сдал. */
export type TestResult = {
  studentId: number
  studentName: string
  /** Лучший результат (BR-048). */
  scorePct: number | null
  submittedAt: string | null
  attempts: number
  /** «Сдал / Не сдал»; null — без проходного балла или без сдачи. */
  passed: boolean | null
}
export type SubmittedResult = TestResult & { scorePct: number; submittedAt: string }

export type CreateTestRequest = {
  groupId: number
  lessonId: number | null
  title: string
  isExam: boolean
  deadline: string | null
  questions: Question[]
} & TestSettings

/** POST /me/teacher/groups/:id/tests/from-course — выдача теста курса копией (BR-066). */
export type IssueCourseTestRequest = { groupId: number; materialId: number; lessonId: number | null; deadline: string | null; isExam: boolean } & TestSettings

export type HomeworkMode = 'online' | 'teacher_mark'
export type TeacherHomework = {
  id: number
  groupId: number
  lessonId: number | null
  title: string
  body: string
  mode: HomeworkMode
  deadline: string | null
  acceptLate: boolean
  fromCourse: boolean
  /** Материал курса, из которого создано задание (задание урока); null — своё. */
  sourceMaterialId: number | null
  createdAt: string
}
export type HomeworkPage = { items: TeacherHomework[] | null; total: number; page: number; pageSize: number }

/** Новое задание (BR-047, BR-058): online — срок обязателен; teacher_mark — без срока; режим после создания не меняется. */
export type CreateHomeworkRequest = { title: string; body: string; mode: HomeworkMode; deadline: string | null; lessonId: number | null; acceptLate: boolean }

/** Статус сдачи: не сдано, сдано, сдано после срока, проверено (оценка), отмечено (Сдал/Не сдал). */
export type SubmissionStatus = 'not_submitted' | 'submitted' | 'late' | 'reviewed' | 'marked'
export type HomeworkSubmission = {
  studentId: number
  studentName: string
  status: SubmissionStatus
  text: string
  fileIds: number[] | null
  /** Файлы сдачи с именем, типом и размером (BR-058); у файлов, загруженных без имени, name пустой. */
  files: SubmissionFile[] | null
  submittedAt: string | null
  grade: number | null
  /** Шкала, по которой поставлена оценка (5 или 100). */
  gradeScale: number | null
  passed: boolean | null
  comment: string
  reviewedAt: string | null
}
/** Проверка: online — grade по шкале центра; teacher_mark — passed. */
export type ReviewRequest = { grade?: number; passed?: boolean; comment: string }

/** Достижение месяца (BR-052): выдаёт система по журналу, тестам и ДЗ. */
/** История урока (LRN-TCH-060): текст преподавателя для учеников и родителей группы; реакции — счётчики набора. */
export type StoryReaction = 'like' | 'love' | 'clap' | 'smile' | 'wow'
export type LessonStory = {
  id: number
  lessonId: number
  text: string
  reactions: Partial<Record<StoryReaction, number>> | null
  createdAt: string
  updatedAt: string
}

export type GroupAchievement = {
  kind: string
  title: string
  period: string
  studentId: number
  studentName: string
  value: number
}

/* ── W3: доход и выплаты ──────────────────────────────────────────────── */

export type SalaryEntryKind = 'advance' | 'fine' | 'bonus'
export type SalaryEntry = { id: number; kind: SalaryEntryKind; amount: number; reason: string; period: string; createdAt: string }

/** Статус месяца: идёт (accrued), к выплате, выплачен частично, выплачен. */
export type SalaryMonthStatus = 'accrued' | 'to_pay' | 'partial' | 'paid'
export type SalaryMonth = { period: string; net: number; paid: number; status: SalaryMonthStatus; method: string; lastPaidAt: string | null }

export type PayoutMethodKind = 'card' | 'wallet' | 'bank' | 'cash'
export type SalaryPayout = { id: number; period: string; amount: number; paidAt: string; method: PayoutMethodKind; txNo: string; receiptNote: string }

/** Способ получения: только маска реквизитов (BR-054); method '' — не указан. */
export type PayoutMethod = { method: PayoutMethodKind | ''; mask: string; updatedAt: string | null }
export type PayoutMethodRequest = { method: PayoutMethodKind; requisites: string }

export type IncomeCertificate = {
  centerName: string
  teacherName: string
  from: string
  to: string
  months: SalaryMonth[] | null
  totalAccrued: number
  totalPaid: number
  issuedAt: string
}

export type RatingAvg = { avg: number | null; count: number }
export type TeacherRatings = { lessons: RatingAvg; courses: ({ courseId: number; title: string } & RatingAvg)[] | null }
