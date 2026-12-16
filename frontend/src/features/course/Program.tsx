/* «Программа и материалы» (PLT-MKT-030): модуль → урок → материал. Добавление, переименование, удаление (с подтверждением).
   Счётчики уроков и тестов курса пересчитывает сервер. */
import { FilePlus, Pencil, Plus, Trash2 } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Panel } from '@/global/components/Panel'
import { Button } from '@/components/ui/button'
import {
  useAddLessonMutation,
  useAddMaterialMutation,
  useAddModuleMutation,
  useRemoveLessonMutation,
  useRemoveMaterialMutation,
  useRemoveModuleMutation,
  useRenameLessonMutation,
  useRenameModuleMutation,
} from './api/courseApi'
import type { CourseModule, CourseView, Lesson, Material } from './api/types'
import { ConfirmDelete, MaterialDialog, NameDialog } from './dialogs'

/** Что открыто: добавить или переименовать модуль/урок, добавить материал, удалить. */
type Open =
  | { kind: 'module'; module?: CourseModule }
  | { kind: 'lesson'; moduleId: number; lesson?: Lesson }
  | { kind: 'material'; lessonId: number }
  | { kind: 'delete'; what: 'module' | 'lesson' | 'material'; id: number; name: string }
  | null

export function Program({ view }: { view: CourseView }) {
  const { t } = useTranslation()
  const id = view.course.id
  const [open, setOpen] = useState<Open>(null)
  const [addModule, s1] = useAddModuleMutation()
  const [renameModule, s2] = useRenameModuleMutation()
  const [removeModule, s3] = useRemoveModuleMutation()
  const [addLesson, s4] = useAddLessonMutation()
  const [renameLesson, s5] = useRenameLessonMutation()
  const [removeLesson, s6] = useRemoveLessonMutation()
  const [addMaterial, s7] = useAddMaterialMutation()
  const [removeMaterial, s8] = useRemoveMaterialMutation()
  const busy = [s1, s2, s3, s4, s5, s6, s7, s8].some(s => s.isLoading)
  const close = () => setOpen(null)

  const remove = async () => {
    if (open?.kind !== 'delete') return
    const req =
      open.what === 'module'
        ? removeModule({ id, moduleId: open.id })
        : open.what === 'lesson'
          ? removeLesson({ id, lessonId: open.id })
          : removeMaterial({ id, materialId: open.id })
    try {
      await req.unwrap()
      toast.success(t('course.program.deleted', { name: open.name }))
      close()
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <div className="flex flex-col gap-4">
      {view.modules.length === 0 && <Panel className="py-10 text-center text-xs text-slate-400">{t('course.program.empty')}</Panel>}
      {view.modules.map(m => (
        <Panel key={m.id} className="overflow-hidden" aria-label={m.title}>
          <div className="flex flex-wrap items-center justify-between gap-2 border-b border-slate-100 px-4 py-3 sm:px-5">
            <h3 className="text-sm font-bold text-heading">{m.title}</h3>
            {view.canEdit && (
              <div className="flex flex-wrap gap-1.5">
                <Button size="sm" variant="outline" onClick={() => setOpen({ kind: 'lesson', moduleId: m.id })}>
                  <Plus aria-hidden />
                  {t('course.program.addLesson')}
                </Button>
                <Button size="icon-sm" variant="ghost" aria-label={t('course.program.renameModule', { name: m.title })} onClick={() => setOpen({ kind: 'module', module: m })}>
                  <Pencil aria-hidden />
                </Button>
                <Button size="icon-sm" variant="ghost" className="text-rose-600" aria-label={t('course.program.deleteModule', { name: m.title })} onClick={() => setOpen({ kind: 'delete', what: 'module', id: m.id, name: m.title })}>
                  <Trash2 aria-hidden />
                </Button>
              </div>
            )}
          </div>
          <ul className="divide-y divide-slate-100">
            {m.lessons.map(l => (
              <li key={l.id} className="flex flex-col gap-2 px-4 py-3 sm:px-5" aria-label={l.title}>
                <div className="flex flex-wrap items-center justify-between gap-2">
                  <span className="text-xs font-semibold text-slate-800">{l.title}</span>
                  {view.canEdit && (
                    <div className="flex gap-1">
                      <Button size="icon-sm" variant="ghost" aria-label={t('course.program.addMaterialTo', { name: l.title })} onClick={() => setOpen({ kind: 'material', lessonId: l.id })}>
                        <FilePlus aria-hidden />
                      </Button>
                      <Button size="icon-sm" variant="ghost" aria-label={t('course.program.renameLesson', { name: l.title })} onClick={() => setOpen({ kind: 'lesson', moduleId: m.id, lesson: l })}>
                        <Pencil aria-hidden />
                      </Button>
                      <Button size="icon-sm" variant="ghost" className="text-rose-600" aria-label={t('course.program.deleteLesson', { name: l.title })} onClick={() => setOpen({ kind: 'delete', what: 'lesson', id: l.id, name: l.title })}>
                        <Trash2 aria-hidden />
                      </Button>
                    </div>
                  )}
                </div>
                {l.materials.length > 0 && (
                  <ul className="flex flex-wrap gap-1.5">
                    {l.materials.map(mat => (
                      <MaterialChip key={mat.id} m={mat} canEdit={view.canEdit} onDelete={() => setOpen({ kind: 'delete', what: 'material', id: mat.id, name: mat.name })} />
                    ))}
                  </ul>
                )}
              </li>
            ))}
          </ul>
        </Panel>
      ))}
      {view.canEdit && (
        <Button variant="outline" className="self-start" onClick={() => setOpen({ kind: 'module' })}>
          <Plus aria-hidden />
          {t('course.program.addModule')}
        </Button>
      )}

      <NameDialog
        open={open?.kind === 'module'}
        title={open?.kind === 'module' && open.module ? t('course.program.renameModuleTitle') : t('course.program.addModule')}
        label={t('course.program.moduleName')}
        initial={open?.kind === 'module' ? (open.module?.title ?? '') : ''}
        busy={busy}
        onClose={close}
        onSave={title => (open?.kind === 'module' && open.module ? renameModule({ id, moduleId: open.module.id, title }).unwrap() : addModule({ id, title }).unwrap())}
      />
      <NameDialog
        open={open?.kind === 'lesson'}
        title={open?.kind === 'lesson' && open.lesson ? t('course.program.renameLessonTitle') : t('course.program.addLesson')}
        label={t('course.program.lessonName')}
        initial={open?.kind === 'lesson' ? (open.lesson?.title ?? '') : ''}
        busy={busy}
        onClose={close}
        onSave={title =>
          open?.kind === 'lesson' && open.lesson
            ? renameLesson({ id, lessonId: open.lesson.id, title }).unwrap()
            : addLesson({ id, moduleId: open?.kind === 'lesson' ? open.moduleId : 0, title }).unwrap()
        }
      />
      <MaterialDialog open={open?.kind === 'material'} busy={busy} onClose={close} onSave={v => addMaterial({ id, lessonId: open?.kind === 'material' ? open.lessonId : 0, ...v }).unwrap()} />
      <ConfirmDelete
        open={open?.kind === 'delete'}
        title={open?.kind === 'delete' ? t(`course.program.confirm.${open.what}`, { name: open.name }) : ''}
        text={open?.kind === 'delete' && open.what === 'module' ? t('course.program.confirmModuleText') : t('course.program.confirmText')}
        busy={busy}
        onClose={close}
        onConfirm={remove}
      />
    </div>
  )
}

function MaterialChip({ m, canEdit, onDelete }: { m: Material; canEdit: boolean; onDelete: () => void }) {
  const { t } = useTranslation()
  return (
    <li className="flex items-center gap-1.5 rounded-lg border border-slate-200 bg-slate-50 py-1 pr-1 pl-2.5 text-[11px] text-slate-600">
      <span className="font-semibold text-slate-700">{t(`course.materials.${m.type}`)}</span>
      <span>{m.name}</span>
      <span className="text-slate-400">· {m.size}</span>
      {canEdit && (
        <button type="button" className="rounded p-0.5 text-slate-400 hover:bg-rose-50 hover:text-rose-600" aria-label={t('course.program.deleteMaterial', { name: m.name })} onClick={onDelete}>
          <Trash2 className="size-3.5" aria-hidden />
        </button>
      )}
    </li>
  )
}
