/* Раздел «Материалы» преподавателя (LRN-TCH-030, BR-043): «Мои курсы» (личные курсы, «Новый курс») и «Каталог центра»
   (курсы с разрешением центра, только просмотр). Вкладка, поиск и направление — в адресе; по 10 на странице. */
import { ChevronRight, Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useNavigate } from 'react-router'
import { Button } from '@/components/ui/button'
import { FilterSelect, SearchInput } from '@/global/components/filters'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Segmented } from '@/global/components/Segmented'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { PAGE_SIZE } from '@/lib/pager'
import { useCenterCatalogQuery, useMyCoursesQuery } from '../api/teacherApi'
import { directionsOf, filterCourses } from '../lib/courses'
import { CourseCover } from './components/CourseCover'
import { CourseForm } from './components/CourseForm'

const TABS = ['mine', 'catalog'] as const
type Tab = (typeof TABS)[number]

export function Materials() {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const filters = useUrlFilters({ tab: 'mine', q: '', dir: '' }, { tab: TABS })
  const tab = filters.values.tab as Tab
  const mine = useMyCoursesQuery(undefined, { skip: tab !== 'mine' })
  const catalog = useCenterCatalogQuery(undefined, { skip: tab !== 'catalog' })
  const q = tab === 'mine' ? mine : catalog
  const [creating, setCreating] = useState(false)

  const all = q.data ?? []
  const view = paginate(filterCourses(all, filters.values.q, filters.values.dir), filters.page, PAGE_SIZE)
  const searching = filters.isFiltered(['q', 'dir'])

  return (
    <div className="flex flex-col gap-4">
      <Segmented
        label={t('teacher.courses.tabsLabel')}
        value={tab}
        options={TABS.map(v => ({ value: v, label: t(`teacher.courses.tabs.${v}`) }))}
        // смена вкладки сбрасывает поиск, направление и страницу одним переходом
        onChange={v => navigate({ search: v === 'mine' ? '' : `?tab=${v}` }, { replace: true })}
      />
      <div className="flex flex-col gap-2 sm:flex-row sm:items-center">
        <div className="flex-1">
          <SearchInput key={tab} value={filters.values.q} onChange={v => filters.set('q', v)} label={t('teacher.courses.search')} placeholder={t('teacher.courses.search')} />
        </div>
        <FilterSelect label={t('teacher.courses.direction')} value={filters.values.dir} onChange={v => filters.set('dir', v)}>
          <option value="">{t('teacher.courses.allDirections')}</option>
          {directionsOf(all).map(d => (
            <option key={d} value={d}>
              {d}
            </option>
          ))}
        </FilterSelect>
        {tab === 'mine' && (
          <Button size="lg" onClick={() => setCreating(true)}>
            <Plus className="size-4" aria-hidden />
            {t('teacher.courses.new')}
          </Button>
        )}
      </div>
      {tab === 'catalog' && <p className="text-[11px] text-slate-500">{t('teacher.courses.catalogHint')}</p>}
      <Panel className="overflow-hidden">
        {q.error && !q.data ? (
          <QueryError error={q.error} onRetry={() => q.refetch()} />
        ) : !q.data ? (
          <ListSkeleton cards />
        ) : view.total === 0 ? (
          <ListEmpty
            text={searching ? t('teacher.courses.notFound') : t(`teacher.courses.empty.${tab}`)}
            onReset={searching ? () => filters.reset(['q', 'dir']) : undefined}
          />
        ) : (
          <>
            <ul className="divide-y divide-slate-100">
              {view.items.map(c => (
                <li key={c.id}>
                  <Link to={`/teacher/materials/courses/${c.id}`} className="flex items-center gap-3 px-4 py-3 transition hover:bg-slate-50 sm:px-5">
                    <CourseCover cover={c.cover} className="size-14 rounded-xl" />
                    <div className="min-w-0 flex-1">
                      <div className="truncate text-sm font-semibold text-heading">{c.title}</div>
                      <div className="truncate text-[11px] text-slate-500">{c.direction}</div>
                      <div className="mt-0.5 text-[11px] text-slate-500">{t('teacher.courses.counts', { lessons: c.lessons, tests: c.tests })}</div>
                    </div>
                    <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                  </Link>
                </li>
              ))}
            </ul>
            <Pager page={view.page} total={view.total} onPage={filters.setPage} />
          </>
        )}
      </Panel>
      {creating && <CourseForm onClose={() => setCreating(false)} onCreated={id => navigate(`/teacher/materials/courses/${id}`)} />}
    </div>
  )
}
