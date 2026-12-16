/* Вкладка раздела в адресе (?tab=): «Мои методики», «Каталог», «Заявки», «Мои курсы». */
import { useUrlFilters } from '@/global/hooks/use-url-filters'

export const TABS = ['methods', 'catalog', 'requests', 'own'] as const
export type CoursesTab = (typeof TABS)[number]

export function useCoursesTab() {
  const f = useUrlFilters({ tab: 'methods' }, { tab: TABS })
  return { tab: f.values.tab as CoursesTab, setTab: (x: CoursesTab) => f.set('tab', x) }
}
