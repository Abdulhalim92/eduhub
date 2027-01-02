/* ДЗ группы (LRN-TCH-050): «Новое задание» и список — название, режим, срок, задание из курса; задание открывает проверку сдач.
   Задание урока (из материала курса, LRN-TCH-030) показывает урок и материал. Страницы по 10 — на сервере. */
import { ChevronRight, Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { useDates } from '@/lib/dates'
import { useGroupHomeworksQuery, useGroupMaterialsQuery } from '../../api/teacherApi'
import { materialIndex } from '../../lib/groupMaterials'
import { HomeworkForm } from '../../homework/components/HomeworkForm'

export function HomeworkTab({ groupId }: { groupId: number }) {
  const { t } = useTranslation()
  const dates = useDates()
  const [page, setPage] = useState(1)
  const q = useGroupHomeworksQuery({ id: groupId, page })
  const items = q.currentData?.items ?? []
  // названия материалов и уроков для заданий урока; без курса — просто «из курса»
  const source = materialIndex(useGroupMaterialsQuery(groupId).data?.modules)
  const [creating, setCreating] = useState(false)

  return (
    <div className="flex flex-col gap-3">
      <Button size="lg" className="self-stretch sm:self-start" onClick={() => setCreating(true)}>
        <Plus className="size-4" aria-hidden />
        {t('teacher.homework.new')}
      </Button>
      <Panel className="overflow-hidden">
        {q.error && !q.currentData ? (
          <QueryError error={q.error} onRetry={() => q.refetch()} />
        ) : !q.currentData ? (
          <ListSkeleton />
        ) : items.length === 0 ? (
          <ListEmpty text={t('teacher.homework.empty')} />
        ) : (
          <>
            <ul className="divide-y divide-slate-100">
              {items.map(h => (
                <li key={h.id}>
                  <Link to={`/teacher/groups/${groupId}/homeworks/${h.id}`} className="flex items-center gap-3 px-4 py-3 transition hover:bg-slate-50 sm:px-5">
                    <div className="min-w-0 flex-1">
                      <div className="flex items-start justify-between gap-3">
                        <span className="text-sm font-semibold text-heading">{h.title}</span>
                        <StatusBadge tone={h.mode === 'online' ? 'indigo' : 'slate'}>{t(`teacher.homework.mode.${h.mode}`)}</StatusBadge>
                      </div>
                      {h.body && <p className="mt-1 line-clamp-2 text-xs text-slate-600">{h.body}</p>}
                      <p className="mt-1 text-[11px] text-slate-500">
                        {t('teacher.homework.given', { date: dates.date(h.createdAt) })}
                        {h.deadline && ` · ${t('teacher.homework.deadline', { date: dates.dateTime(h.deadline) })}`}
                        {(() => {
                          const from = h.sourceMaterialId ? source.get(h.sourceMaterialId) : undefined
                          if (from) return ` · ${t('teacher.homework.fromLesson', from)}`
                          return h.fromCourse ? ` · ${t('teacher.homework.fromCourse')}` : null
                        })()}
                        {h.mode === 'online' && !h.acceptLate && ` · ${t('teacher.homework.noLate')}`}
                      </p>
                    </div>
                    <ChevronRight className="size-4 shrink-0 text-slate-400" aria-hidden />
                  </Link>
                </li>
              ))}
            </ul>
            <Pager page={page} total={q.currentData.total} onPage={setPage} />
          </>
        )}
      </Panel>
      {creating && <HomeworkForm groupId={groupId} onClose={() => setCreating(false)} />}
    </div>
  )
}
