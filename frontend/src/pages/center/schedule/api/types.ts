/* «Расписание» (CTR-SCH-010): недельная сетка занятий активных групп. Ответ сервера — backend/internal/modules/cabinet/schedule.go. */

export interface ScheduleLesson {
  groupId: number
  group: string
  course: string
  branch: string
  teacherId: number
  teacher: string
  start: string
  end: string
  members: number
  capacity: number
}

/** День недели: index 0 — понедельник; занятия по времени начала. */
export interface ScheduleDay {
  day: string
  index: number
  lessons: ScheduleLesson[]
}

export interface ScheduleResponse {
  days: ScheduleDay[]
  totals: { groups: number; lessons: number }
  options: { branches: string[]; teachers: { id: number; name: string }[] }
}

export interface ScheduleQuery {
  centerId: number
  branch: string
  teacherId: string
}
