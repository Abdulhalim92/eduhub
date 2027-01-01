/* Курсы преподавателя (LRN-TCH-030, BR-042, BR-043): направления, типы материалов, обложка, поиск и проверка форм.
   Правила решает сервер; здесь — те же границы для подсказки до отправки. */
import type { CourseCard, CourseContent, MaterialType } from '../api/types'

/** Направления курса, которые принимает сервер. */
export const DIRECTIONS = ['Языки', 'Подготовка к НЦТ', 'IT и программирование', 'Математика', 'Творчество'] as const

export const MATERIAL_TYPES: MaterialType[] = ['plan', 'video', 'pdf', 'slides', 'audio', 'test', 'homework', 'practice', 'link']

/** Обложка — только предподписанная ссылка хранилища; путь ресурса другого кабинета (src/assets/…) здесь не открыть. */
export const coverUrl = (cover: string) => (/^https?:\/\//.test(cover) ? cover : null)

/** Поиск по названию и описанию, фильтр по направлению; порядок — по названию, затем id. */
export function filterCourses(items: CourseCard[], q: string, direction: string) {
  const needle = q.trim().toLowerCase()
  return items
    .filter(c => (!direction || c.direction === direction) && (!needle || c.title.toLowerCase().includes(needle) || c.description.toLowerCase().includes(needle)))
    .sort((a, b) => a.title.localeCompare(b.title) || a.id - b.id)
}

/** Направления, которые встречаются в списке (каталог центра может содержать направления вне списка сервера). */
export const directionsOf = (items: CourseCard[]) => [...new Set([...DIRECTIONS, ...items.map(c => c.direction)])].filter(d => items.some(c => c.direction === d))

export type CourseDraft = { title: string; direction: string; description: string }
type CourseField = 'title' | 'direction' | 'description'

export function courseProblems(d: CourseDraft): Partial<Record<CourseField, true>> {
  const out: Partial<Record<CourseField, true>> = {}
  const n = [...d.title.trim()].length
  if (n < 3 || n > 80) out.title = true
  if (!(DIRECTIONS as readonly string[]).includes(d.direction)) out.direction = true
  if ([...d.description].length > 600) out.description = true
  return out
}

/** Название модуля — 2..80, урока и материала — 2..100 символов. */
export const nameOk = (name: string, max: number) => {
  const n = [...name.trim()].length
  return n >= 2 && n <= max
}

export type MaterialDraft = { type: MaterialType; name: string; questions: string }

export function materialProblems(d: MaterialDraft): Partial<Record<'name' | 'questions', true>> {
  const out: Partial<Record<'name' | 'questions', true>> = {}
  if (!nameOk(d.name, 100)) out.name = true
  const q = Number(d.questions)
  if (d.type === 'test' && (!Number.isInteger(q) || q < 1 || q > 100)) out.questions = true
  return out
}

/** Сводка программы: модули, уроки, материалы. */
export function programStats(c: CourseContent | null) {
  const modules = c?.modules ?? []
  const lessons = modules.flatMap(m => m.lessons ?? [])
  return { modules: modules.length, lessons: lessons.length, materials: lessons.reduce((n, l) => n + (l.materials?.length ?? 0), 0) }
}
