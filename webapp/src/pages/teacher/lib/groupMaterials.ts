/* Вкладка «Материалы» группы (LRN-TCH-030, BR-065): фильтр по видимости и поиск по названию, страницы по урокам. */
import type { BadgeTone } from '@/global/components/StatusBadge'
import type { GroupMaterialLesson, GroupMaterialModule, GroupMaterialRow } from '../api/types'

export const VIS_FILTERS = ['all', 'visible', 'hidden', 'unopened'] as const
export type VisFilter = (typeof VIS_FILTERS)[number]

/** Материал подходит под фильтр: видимость сейчас или «есть не открывшие» (только видимые ученикам). */
export function matchesFilter(m: GroupMaterialRow, f: VisFilter, q: string) {
  if (q && !m.name.toLowerCase().includes(q.trim().toLowerCase())) return false
  if (f === 'visible') return m.visibleNow
  if (f === 'hidden') return !m.visibleNow
  if (f === 'unopened') return m.visibleNow && m.opened < m.students
  return true
}

export type LessonRow = GroupMaterialLesson & { module: string }

/** Уроки с подходящими материалами (только подходящие материалы), в порядке программы. */
export function filterLessons(modules: GroupMaterialModule[], f: VisFilter, q: string): LessonRow[] {
  const out: LessonRow[] = []
  for (const m of modules)
    for (const l of m.lessons) {
      const materials = l.materials.filter(x => matchesFilter(x, f, q))
      if (materials.length > 0) out.push({ ...l, module: m.title, materials })
    }
  return out
}

/** Состояние материала для метки: скрыт, откроется позже или виден. */
export type VisState = 'draft' | 'scheduled' | 'visible'
export const VIS_TONE: Record<VisState, BadgeTone> = { visible: 'emerald', scheduled: 'amber', draft: 'slate' }

export const visState = (m: { status: string; visibleNow: boolean }): VisState =>
  m.visibleNow ? 'visible' : m.status === 'draft' ? 'draft' : 'scheduled'

/** Материал по id во всей программе (для задания урока во вкладке «ДЗ»). */
export function materialIndex(modules: GroupMaterialModule[] | undefined) {
  const idx = new Map<number, { name: string; lesson: string }>()
  for (const m of modules ?? []) for (const l of m.lessons) for (const x of l.materials) idx.set(x.id, { name: x.name, lesson: l.title })
  return idx
}
