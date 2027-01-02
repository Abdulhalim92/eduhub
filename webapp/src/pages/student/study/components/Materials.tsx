/* Программа курса группы: модуль → урок → материал (LRN-PRN-030). Видны только открытые ученику материалы (BR-065);
   материал с содержимым открывается в окне, первое открытие запоминает сервер. */
import { ChevronDown, FileText, ListChecks, Presentation, ScrollText, Video, type LucideIcon } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { StatusBadge } from '@/global/components/StatusBadge'
import { ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { useMyMaterialsQuery } from '../../api/studentApi'
import type { MaterialType, ProgramMaterial } from '../../api/types'
import { MaterialDialog } from './MaterialDialog'

const ICONS: Record<string, LucideIcon> = { plan: ScrollText, video: Video, pdf: FileText, slides: Presentation, test: ListChecks }
const TYPES = ['plan', 'video', 'pdf', 'slides', 'test', 'homework', 'practice', 'audio', 'link'] as const satisfies readonly MaterialType[]

const typeKey = (type: string) => `student.materials.types.${(TYPES as readonly string[]).includes(type) ? (type as (typeof TYPES)[number]) : 'other'}` as const

export function Materials() {
  const { t } = useTranslation()
  const q = useMyMaterialsQuery()
  const [open, setOpen] = useState<ProgramMaterial | null>(null)
  const close = () => {
    setOpen(null)
    // отметка «открыт» обновляется после закрытия окна
    void q.refetch()
  }

  if (q.error && !q.data) return <Panel><QueryError error={q.error} onRetry={() => q.refetch()} /></Panel>
  if (!q.data) return <Panel><ListSkeleton cards /></Panel>

  const modules = q.data.program.modules ?? []
  if (!q.data.course) return <Panel><ListEmpty text={t('student.materials.noGroup')} /></Panel>

  return (
    <div className="flex flex-col gap-3">
      <div>
        <h2 className="text-base font-extrabold text-heading">{t('student.materials.course', { name: q.data.course })}</h2>
        <p className="mt-1 text-xs text-slate-500">{t('student.materials.viewOnly')}</p>
      </div>
      {modules.length === 0 ? (
        <Panel><ListEmpty text={t('student.materials.empty')} /></Panel>
      ) : (
        modules.map((m, i) => {
          const lessons = m.lessons ?? []
          return (
            <Panel key={m.id} className="overflow-hidden">
              <details open={i === 0} className="group">
                <summary className="flex min-h-14 cursor-pointer list-none items-center justify-between gap-3 px-4 py-3 sm:px-5 [&::-webkit-details-marker]:hidden">
                  <span className="min-w-0">
                    <span className="block text-sm font-bold text-heading">{m.title}</span>
                    <span className="block text-[11px] text-slate-500">{t('student.materials.lessons', { count: lessons.length })}</span>
                  </span>
                  <ChevronDown className="size-4 shrink-0 text-slate-400 transition group-open:rotate-180" aria-hidden />
                </summary>
                <ol className="divide-y divide-slate-100 border-t border-slate-100">
                  {lessons.map(l => {
                    const materials = l.materials ?? []
                    return (
                      <li key={l.id} className="px-4 py-3 sm:px-5">
                        <div className="text-sm font-semibold text-heading">{l.title}</div>
                        {materials.length === 0 ? (
                          <p className="mt-1 text-[11px] text-slate-400">{t('student.materials.noMaterials')}</p>
                        ) : (
                          <ul className="mt-2 flex flex-col gap-1.5">
                            {materials.map(mat => {
                              const Icon = ICONS[mat.type] ?? FileText
                              const row = (
                                <>
                                  <span className="flex size-7 shrink-0 items-center justify-center rounded-lg bg-brand-subtle text-brand" aria-hidden>
                                    <Icon className="size-3.5" />
                                  </span>
                                  <span className="min-w-0 flex-1 truncate text-heading">{mat.name}</span>
                                  {mat.hasContent && !mat.opened && <StatusBadge tone="indigo">{t('student.materials.new')}</StatusBadge>}
                                  <span className="shrink-0 text-[11px] text-slate-400">{t(typeKey(mat.type))}</span>
                                </>
                              )
                              return (
                                <li key={mat.id}>
                                  {mat.hasContent ? (
                                    <button
                                      type="button"
                                      onClick={() => setOpen(mat)}
                                      className="flex min-h-10 w-full items-center gap-2.5 rounded-lg text-left text-xs transition hover:bg-slate-50"
                                    >
                                      {row}
                                    </button>
                                  ) : (
                                    <div className="flex min-h-10 items-center gap-2.5 text-xs">{row}</div>
                                  )}
                                </li>
                              )
                            })}
                          </ul>
                        )}
                      </li>
                    )
                  })}
                </ol>
              </details>
            </Panel>
          )
        })
      )}
      {open && <MaterialDialog id={open.id} name={open.name} onClose={close} />}
    </div>
  )
}
