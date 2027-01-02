/* «Группы» кабинета центра (CTR-GRP-010) и расписание групп (CTR-SCH-010). Ответы сервера — backend/internal/modules/cabinet/groups.go. */

export type GroupStatus = 'active' | 'archived'

export interface Group {
  id: number
  name: string
  course: string
  branch: string
  teacherId: number
  teacher: string
  status: GroupStatus
  statusLabel: string
  /** Дни недели занятий: 0 — понедельник. */
  days: number[]
  startTime: string
  durationMin: number
  endTime: string
  /** Подпись дней: «Пн, Ср, Пт». */
  schedule: string
  hwPoints: number
  visitPoints: number
  examDay: number
  examDayLabel: string
  examPoints: number
  /** Дата (YYYY-MM-DD или ISO). */
  startsAt: string
  endsAt: string
  capacity: number
  /** Цена группы в месяц, сомони (CTR-FIN-050); 0 — не задана. */
  price: number
  members: number
  /** Занято меньше половины мест — решает сервер. */
  lowFill: boolean
}

/** Справочники форм и фильтров. schedules — готовые наборы дней для быстрого выбора («Пн, Ср, Пт»), days — подписи дней недели; допустим любой набор. */
export interface GroupOptions {
  courses: string[]
  branches: string[]
  teachers: { id: number; name: string }[]
  schedules: string[]
  days: string[]
}

export interface GroupsQuery {
  centerId: number
  course: string
  branch: string
  teacherId: string
  status: string
  page: number
  pageSize: number
}

export interface GroupsResponse {
  items: Group[]
  total: number
  options: GroupOptions
}

export interface GroupStudent {
  id: number
  name: string
  phone: string
  status: 'active' | 'blocked'
  joinedAt: string
}

/** GET /centers/{id}/groups/{gid}: группа, состав, кого можно добавить, справочники для правки. */
export interface GroupDetail {
  group: Group
  students: GroupStudent[]
  available: { id: number; name: string; phone?: string }[]
  options: GroupOptions
}

/** Создание и правка группы. Даты — YYYY-MM-DD; status — только при правке. */
export interface GroupInput {
  name: string
  course: string
  branch: string
  teacherId: number
  /** Дни занятий 0..6 (Пн..Вс), от одного до семи, любой набор (CTR-GRP-010). */
  days: number[]
  startTime: string
  durationMin: number
  hwPoints: number
  visitPoints: number
  examDay: number
  examPoints: number
  capacity: number
  /** Цена в месяц, сомони: 0–100 000. Без неё сервер обнулит цену при правке. */
  price: number
  startsAt: string
  endsAt: string
  status?: GroupStatus
}
