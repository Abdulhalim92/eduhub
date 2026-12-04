import type { Course } from './api/types'

/** Страница курса (PLT-MKT-020). */
export const courseUrl = (c: Pick<Course, 'id'>) => `/platform/marketplace/courses/${c.id}`
