/* Программа курса: модули → уроки → материалы (тип, название, условный размер). У своего курса (canEdit) — добавление,
   переименование и удаление через меню; у курса центра — только просмотр. Материал открывает окно содержимого (BR-065), тест —
   банк вопросов (BR-066). */
import {
  FileText,
  Headphones,
  Link2,
  ListChecks,
  MoreVertical,
  NotebookPen,
  PencilRuler,
  Plus,
  Presentation,
  Trash2,
  Video,
  type LucideIcon,
} from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Button } from '@/components/ui/button'
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from '@/components/ui/dropdown-menu'
import { Panel } from '@/global/components/Panel'
import type { CourseContent, CourseLesson, CourseMaterial, CourseModule, MaterialType } from '../../api/types'
import { ContentDialog } from './ContentDialog'
import { MaterialDialog, NameDialog, RemoveDialog } from './ProgramDialogs'

const ICON: Record<MaterialType, LucideIcon> = {
  plan: FileText,
  pdf: FileText,
  video: Video,
  slides: Presentation,
  audio: Headphones,
  test: ListChecks,
  homework: NotebookPen,
  practice: PencilRuler,
  link: Link2,
}

type Dialog =
  | { kind: 'addModule' }
  | { kind: 'renameModule'; m: CourseModule }
  | { kind: 'removeModule'; m: CourseModule }
  | { kind: 'addLesson'; m: CourseModule }
  | { kind: 'renameLesson'; l: CourseLesson }
  | { kind: 'removeLesson'; l: CourseLesson }
  | { kind: 'addMaterial'; l: CourseLesson }
  | { kind: 'removeMaterial'; mat: CourseMaterial }
  | { kind: 'content'; mat: CourseMaterial }

const hasContent = (m: CourseMaterial) => Boolean(m.url || m.body || m.fileId)

type MenuItem = { label: string; onSelect: () => void; danger?: boolean }

function Menu({ label, items }: { label: string; items: MenuItem[] }) {
  return (
    <DropdownMenu>
      <DropdownMenuTrigger asChild>
        <Button type="button" variant="ghost" size="icon" aria-label={label} className="size-9 shrink-0 text-slate-500">
          <MoreVertical className="size-4" aria-hidden />
        </Button>
      </DropdownMenuTrigger>
      <DropdownMenuContent align="end">
        {items.map(i => (
          <DropdownMenuItem key={i.label} variant={i.danger ? 'destructive' : 'default'} onSelect={i.onSelect}>
            {i.label}
          </DropdownMenuItem>
        ))}
      </DropdownMenuContent>
    </DropdownMenu>
  )
}

export function ProgramTree({ courseId, content, canEdit }: { courseId: number; content: CourseContent | null; canEdit: boolean }) {
  const { t } = useTranslation()
  const [dialog, setDialog] = useState<Dialog | null>(null)
  const close = () => setDialog(null)
  const modules = content?.modules ?? []

  return (
    <div className="flex flex-col gap-3">
      <div className="flex items-center justify-between gap-3">
        <h2 className="text-sm font-extrabold text-heading">{t('teacher.courses.program.title')}</h2>
        {canEdit && (
          <Button size="sm" variant="outline" onClick={() => setDialog({ kind: 'addModule' })}>
            <Plus className="size-4" aria-hidden />
            {t('teacher.courses.program.addModule')}
          </Button>
        )}
      </div>
      {modules.length === 0 && (
        <Panel>
          <p className="py-8 text-center text-sm text-slate-500">{canEdit ? t('teacher.courses.program.emptyEdit') : t('teacher.courses.program.empty')}</p>
        </Panel>
      )}
      {modules.map((m, mi) => (
        <Panel key={m.id} className="overflow-hidden">
          <div className="flex items-center gap-2 border-b border-slate-100 px-4 py-2.5 sm:px-5">
            <div className="min-w-0 flex-1">
              <div className="text-[11px] font-semibold text-slate-500">{t('teacher.courses.program.module', { n: mi + 1 })}</div>
              <div className="text-sm font-bold text-heading">{m.title}</div>
            </div>
            {canEdit && (
              <Menu
                label={t('teacher.courses.program.moduleMenu', { name: m.title })}
                items={[
                  { label: t('teacher.courses.program.addLesson'), onSelect: () => setDialog({ kind: 'addLesson', m }) },
                  { label: t('teacher.courses.program.rename'), onSelect: () => setDialog({ kind: 'renameModule', m }) },
                  { label: t('teacher.courses.program.remove'), onSelect: () => setDialog({ kind: 'removeModule', m }), danger: true },
                ]}
              />
            )}
          </div>
          {(m.lessons ?? []).length === 0 ? (
            <p className="px-4 py-3 text-xs text-slate-500 sm:px-5">{t('teacher.courses.program.noLessons')}</p>
          ) : (
            <ol className="divide-y divide-slate-100">
              {(m.lessons ?? []).map((l, li) => (
                <li key={l.id} className="px-4 py-3 sm:px-5">
                  <div className="flex items-center gap-2">
                    <span className="min-w-0 flex-1 text-sm font-semibold text-heading">
                      <span className="mr-1 text-slate-400">{li + 1}.</span>
                      {l.title}
                    </span>
                    {canEdit && (
                      <Menu
                        label={t('teacher.courses.program.lessonMenu', { name: l.title })}
                        items={[
                          { label: t('teacher.courses.program.addMaterial'), onSelect: () => setDialog({ kind: 'addMaterial', l }) },
                          { label: t('teacher.courses.program.rename'), onSelect: () => setDialog({ kind: 'renameLesson', l }) },
                          { label: t('teacher.courses.program.remove'), onSelect: () => setDialog({ kind: 'removeLesson', l }), danger: true },
                        ]}
                      />
                    )}
                  </div>
                  {(l.materials ?? []).length > 0 && (
                    <ul className="mt-2 flex flex-col gap-1.5">
                      {(l.materials ?? []).map(mat => {
                        const Icon = ICON[mat.type] ?? FileText
                        return (
                          <li key={mat.id} className="flex items-center gap-2.5 rounded-xl bg-slate-50 px-3 py-2">
                            {mat.type === 'test' ? (
                              // тест курса: банк вопросов и режим набора (BR-066)
                              <Link
                                to={`/teacher/materials/courses/${courseId}/quiz/${mat.id}`}
                                aria-label={t('teacher.courseQuiz.open', { name: mat.name })}
                                className="flex min-w-0 flex-1 items-center gap-2.5 text-left"
                              >
                                <Icon className="size-4 shrink-0 text-brand" aria-hidden />
                                <div className="min-w-0 flex-1">
                                  <div className="truncate text-xs font-semibold text-heading">{mat.name}</div>
                                  <div className="text-[11px] text-slate-500">
                                    {t('teacher.courses.materialType.test')}
                                    {' · '}
                                    {mat.quiz?.questions.length
                                      ? [mat.size, mat.quiz.drawCount && t('teacher.courseQuiz.drawShort', { count: mat.quiz.drawCount })].filter(Boolean).join(' · ')
                                      : t('teacher.courseQuiz.emptyBank')}
                                  </div>
                                </div>
                              </Link>
                            ) : (
                              <button
                                type="button"
                                onClick={() => setDialog({ kind: 'content', mat })}
                                aria-label={t('teacher.materialContent.open', { name: mat.name })}
                                className="flex min-w-0 flex-1 items-center gap-2.5 text-left"
                              >
                                <Icon className="size-4 shrink-0 text-brand" aria-hidden />
                                <div className="min-w-0 flex-1">
                                  <div className="truncate text-xs font-semibold text-heading">{mat.name}</div>
                                  <div className="text-[11px] text-slate-500">
                                    {t(`teacher.courses.materialType.${mat.type}`, { defaultValue: mat.type })}
                                    {mat.size && ` · ${mat.size}`}
                                    {' · '}
                                    {hasContent(mat) ? t('teacher.materialContent.has') : t('teacher.materialContent.none')}
                                  </div>
                                </div>
                              </button>
                            )}
                            {canEdit && (
                              <Button
                                type="button"
                                variant="ghost"
                                size="icon"
                                className="size-8 shrink-0 text-slate-400 hover:text-rose-600"
                                aria-label={t('teacher.courses.program.removeMaterialNamed', { name: mat.name })}
                                onClick={() => setDialog({ kind: 'removeMaterial', mat })}
                              >
                                <Trash2 className="size-4" aria-hidden />
                              </Button>
                            )}
                          </li>
                        )
                      })}
                    </ul>
                  )}
                </li>
              ))}
            </ol>
          )}
        </Panel>
      ))}

      {dialog?.kind === 'addModule' && (
        <NameDialog
          courseId={courseId}
          title={t('teacher.courses.program.addModule')}
          label={t('teacher.courses.program.moduleName')}
          max={80}
          edit={title => ({ method: 'POST', path: 'modules', body: { title } })}
          done={t('teacher.courses.program.moduleAdded')}
          onClose={close}
        />
      )}
      {dialog?.kind === 'renameModule' && (
        <NameDialog
          courseId={courseId}
          title={t('teacher.courses.program.renameModule')}
          label={t('teacher.courses.program.moduleName')}
          initial={dialog.m.title}
          max={80}
          edit={title => ({ method: 'PATCH', path: `modules/${dialog.m.id}`, body: { title } })}
          done={t('teacher.courses.program.renamed')}
          onClose={close}
        />
      )}
      {dialog?.kind === 'addLesson' && (
        <NameDialog
          courseId={courseId}
          title={t('teacher.courses.program.addLesson')}
          label={t('teacher.courses.program.lessonName')}
          max={100}
          edit={title => ({ method: 'POST', path: 'lessons', body: { moduleId: dialog.m.id, title } })}
          done={t('teacher.courses.program.lessonAdded')}
          onClose={close}
        />
      )}
      {dialog?.kind === 'renameLesson' && (
        <NameDialog
          courseId={courseId}
          title={t('teacher.courses.program.renameLesson')}
          label={t('teacher.courses.program.lessonName')}
          initial={dialog.l.title}
          max={100}
          edit={title => ({ method: 'PATCH', path: `lessons/${dialog.l.id}`, body: { title } })}
          done={t('teacher.courses.program.renamed')}
          onClose={close}
        />
      )}
      {dialog?.kind === 'content' && <ContentDialog courseId={courseId} material={dialog.mat} canEdit={canEdit} onClose={close} />}
      {dialog?.kind === 'addMaterial' && <MaterialDialog courseId={courseId} lessonId={dialog.l.id} onClose={close} />}
      {dialog?.kind === 'removeModule' && (
        <RemoveDialog
          courseId={courseId}
          title={t('teacher.courses.program.removeModuleTitle')}
          text={t('teacher.courses.program.removeModuleText', { name: dialog.m.title })}
          edit={{ method: 'DELETE', path: `modules/${dialog.m.id}` }}
          done={t('teacher.courses.program.removed')}
          onClose={close}
        />
      )}
      {dialog?.kind === 'removeLesson' && (
        <RemoveDialog
          courseId={courseId}
          title={t('teacher.courses.program.removeLessonTitle')}
          text={t('teacher.courses.program.removeLessonText', { name: dialog.l.title })}
          edit={{ method: 'DELETE', path: `lessons/${dialog.l.id}` }}
          done={t('teacher.courses.program.removed')}
          onClose={close}
        />
      )}
      {dialog?.kind === 'removeMaterial' && (
        <RemoveDialog
          courseId={courseId}
          title={t('teacher.courses.program.removeMaterialTitle')}
          text={t('teacher.courses.program.removeMaterialText', { name: dialog.mat.name })}
          edit={{ method: 'DELETE', path: `materials/${dialog.mat.id}` }}
          done={t('teacher.courses.program.removed')}
          onClose={close}
        />
      )}
    </div>
  )
}
