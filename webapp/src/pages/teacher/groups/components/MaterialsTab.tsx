/* Вкладка «Материалы» группы (LRN-TCH-030, BR-065): уроки прикреплённого курса с материалами, видимость в группе и сколько
   учеников открыли. Фильтр по видимости и поиск — в адресе; страницы по 10 уроков. Материал открывает окно с «Кто открыл». */
import { ChevronRight, Eye, EyeOff } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { FilterChip, SearchInput } from '@/global/components/filters'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { paginate, useUrlFilters } from '@/global/hooks/use-url-filters'
import { parseDay, useDates } from '@/lib/dates'
import { PAGE_SIZE } from '@/lib/pager'
import { useGroupMaterialsQuery } from '../../api/teacherApi'
import type { GroupMaterialRow } from '../../api/types'
import { VIS_FILTERS, VIS_TONE, filterLessons, visState, type VisFilter } from '../../lib/groupMaterials'
import { MaterialSheet } from './MaterialSheet'

export function MaterialsTab({ groupId }: { groupId: number }) {
  const { t } = useTranslation()
  const dates = useDates()
  const filters = useUrlFilters({ vis: 'all', q: '' }, { vis: VIS_FILTERS })
  const vis = filters.values.vis as VisFilter
  const q = useGroupMaterialsQuery(groupId)
  const [open, setOpen] = useState<GroupMaterialRow | null>(null)

  if (q.error && !q.data) return <Panel><QueryError error={q.error} onRetry={() => q.refetch()} /></Panel>
  if (!q.data) return <Panel><ListSkeleton /></Panel>
  if (!q.data.course) return <Panel><ListEmpty text={t('teacher.groupMaterials.noCourse')} /></Panel>

  const lessons = filterLessons(q.data.modules, vis, filters.values.q)
  const view = paginate(lessons, filters.page, PAGE_SIZE)
  const filtered = filters.isFiltered(['vis', 'q'])

  return (
    <div className="flex flex-col gap-3">
      <p className="text-[11px] text-slate-500">{t('teacher.groupMaterials.hint', { course: q.data.course.title })}</p>
      <SearchInput value={filters.values.q} onChange={v => filters.set('q', v)} label={t('teacher.groupMaterials.search')} placeholder={t('teacher.groupMaterials.search')} />
      <div className="flex flex-wrap gap-2" role="group" aria-label={t('teacher.groupMaterials.filterLabel')}>
        {VIS_FILTERS.map(f => (
          <FilterChip key={f} active={vis === f} onClick={() => filters.set('vis', f)}>
            {t(`teacher.groupMaterials.filter.${f}`)}
          </FilterChip>
        ))}
      </div>
      <Panel className="overflow-hidden">
        {view.total === 0 ? (
          <ListEmpty text={filtered ? t('teacher.groupMaterials.notFound') : t('teacher.groupMaterials.empty')} onReset={filtered ? () => filters.reset(['vis', 'q']) : undefined} />
        ) : (
          <>
            <ol className="divide-y divide-slate-100">
              {view.items.map(l => (
                <li key={l.id} className="px-4 py-3 sm:px-5">
                  <div className="text-[11px] text-slate-500">{l.module}</div>
                  <div className="text-sm font-semibold text-heading">{l.title}</div>
                  <ul className="mt-2 flex flex-col gap-1.5">
                    {l.materials.map(m => {
                      const state = visState(m)
                      return (
                        <li key={m.id}>
                          <button
                            type="button"
                            onClick={() => setOpen(m)}
                            className="flex min-h-12 w-full items-center gap-2.5 rounded-xl bg-slate-50 px-3 py-2 text-left transition hover:bg-slate-100"
                          >
                            {m.visibleNow ? <Eye className="size-4 shrink-0 text-emerald-600" aria-hidden /> : <EyeOff className="size-4 shrink-0 text-slate-400" aria-hidden />}
                            <span className="min-w-0 flex-1">
                              <span className="block truncate text-xs font-semibold text-heading">{m.name}</span>
                              <span className="block text-[11px] text-slate-500">
                                {t(`teacher.courses.materialType.${m.type}`, { defaultValue: m.type })}
                                {' · '}
                                {m.hasContent ? t('teacher.materialContent.has') : t('teacher.materialContent.none')}
                                {m.visibleNow && ` · ${t('teacher.groupMaterials.opened', { opened: m.opened, total: m.students })}`}
                              </span>
                            </span>
                            <StatusBadge tone={VIS_TONE[state]}>
                              {state === 'scheduled' && m.openAt ? t('teacher.groupMaterials.state.scheduledOn', { date: dates.dayMonth(parseDay(m.openAt)) }) : t(`teacher.groupMaterials.state.${state}`)}
                            </StatusBadge>
                            <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                          </button>
                        </li>
                      )
                    })}
                  </ul>
                </li>
              ))}
            </ol>
            <Pager page={view.page} total={view.total} onPage={filters.setPage} />
          </>
        )}
      </Panel>
      {open && <MaterialSheet groupId={groupId} id={open.id} name={open.name} onClose={() => setOpen(null)} />}
    </div>
  )
}
