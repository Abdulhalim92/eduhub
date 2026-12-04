/* Курс и его программа «модуль → урок → материал» (PLT-MKT-020…030, PLT-MKT-100). Ответы сервера — backend/internal/modules/marketplace/dto.go.
   Общие для магазина методик платформы и раздела «Материалы и тесты» кабинета центра. */

export type CourseStatus = 'published' | 'draft'

/** Курс каталога. Цена — целые сомони. publishBlockers — чего не хватает для публикации (BR-013), считает сервер. */
export interface Course {
  id: number
  title: string
  direction: string
  description: string
  status: CourseStatus
  price: number
  lessons: number
  tests: number
  /** Центров, получивших курс. */
  buyers: number
  /** Путь к обложке (см. lib/assets). */
  cover: string
  publishBlockers: string[]
}

/** Методический план, видео, документ PDF, презентация, тест с автопроверкой. */
export type MaterialType = 'plan' | 'video' | 'pdf' | 'slides' | 'test'

export interface Material {
  id: number
  type: MaterialType
  name: string
  /** Размер файла («1,2 МБ») или число вопросов теста («10 вопросов») — подпись с сервера. */
  size: string
}

export interface Lesson {
  id: number
  title: string
  materials: Material[]
}

export interface CourseModule {
  id: number
  title: string
  lessons: Lesson[]
}

/** GET /courses/{id} */
export interface CourseResponse {
  course: Course
  content: { modules: CourseModule[] }
  canEdit: boolean
  /** platform — курс платформы, own — собственный курс центра, purchased — купленный. */
  kind: 'platform' | 'own' | 'purchased'
}

/** Курс для экрана: программа и её счётчики. */
export interface CourseView {
  course: Course
  kind: CourseResponse['kind']
  modules: CourseModule[]
  canEdit: boolean
  stats: { modules: number; lessons: number; materials: number; tests: number }
}

