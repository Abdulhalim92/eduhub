/* Домашние задания ученика и ребёнка (LRN-TCH-050, BR-047, BR-058): задание и своя сдача (my). */
export type HomeworkMode = 'online' | 'teacher_mark'
export type SubmissionStatus = 'not_submitted' | 'submitted' | 'late' | 'reviewed' | 'marked'
export type SubmissionFile = { id: number; name: string; contentType: string; sizeBytes: number }
export type MySubmission = {
  status: SubmissionStatus
  text: string
  fileIds: number[] | null
  /** Файлы сдачи с именем (у файлов, загруженных без имени, name пустой), типом и размером. */
  files: SubmissionFile[] | null
  submittedAt: string | null
  grade: number | null
  gradeScale: number | null
  passed: boolean | null
  comment: string
  reviewedAt: string | null
}
export type LearnerHomework = {
  id: number
  title: string
  body: string
  mode: HomeworkMode
  deadline: string | null
  acceptLate: boolean
  fromCourse: boolean
  createdAt: string
  my: MySubmission | null
}
export type HomeworkCounts = { all: number; todo: number; review: number; done: number }
/** Страница списка: фильтр, порядок и счётчики считает сервер (BR-047). */
export type LearnerHomeworkPage = { items: LearnerHomework[]; total: number; counts: HomeworkCounts }
export type HomeworkListArgs = { show: string; page: number }
