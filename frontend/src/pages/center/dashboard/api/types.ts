/* «Дашборд» кабинета центра (CTR-DSH-010). Ответ сервера — backend/internal/modules/cabinet/dashboard.go. */

export interface DashboardKpis {
  students: number
  studentsBlocked: number
  teachers: number
  groupsActive: number
  groupsTotal: number
  branches: number
  branchesActive: number
}

/** Ближайшее занятие; when — подпись с сервера («через 30 мин», «сегодня, 18:00», «завтра, 10:00»). */
export interface UpcomingLesson {
  groupId: number
  group: string
  teacher: string
  start: string
  end: string
  when: string
}

/** Группа с низкой заполненностью: занято меньше половины мест — решает сервер. */
export interface LowFillGroup {
  id: number
  name: string
  course: string
  branch: string
  teacher: string
  members: number
  capacity: number
}

export interface DashboardBranch {
  name: string
  address: string
  status: 'published' | 'pending' | 'returned' | 'rejected'
  statusLabel: string
}

/** GET /centers/{id}/dashboard. upcoming сервер пока не присылает — блок показывает пояснение. */
export interface DashboardResponse {
  kpis: DashboardKpis
  upcoming?: UpcomingLesson[]
  lowFill: LowFillGroup[]
  branches: DashboardBranch[]
  week: { day: string; percent: number }[]
}

export interface Dashboard extends Omit<DashboardResponse, 'upcoming'> {
  /** null — сервер не присылает ближайшие занятия. */
  upcoming: UpcomingLesson[] | null
}
