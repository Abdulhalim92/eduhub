/* Страница курса (LRN-TCH-030, BR-043): обложка, название, направление, описание, программа. Свой личный курс — «Изменить»,
   правка программы и «Передать в центр» (копия в каталог центра, оригинал остаётся). Курс центра — только просмотр. */
import { ChevronLeft, Pencil, Send } from 'lucide-react'
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link, useParams } from 'react-router'
import { toast } from 'sonner'
import { isApiError } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { submitForm } from '@/lib/submit-form'
import { useCourseQuery, useTransferCourseMutation } from '../api/teacherApi'
import type { CourseCard } from '../api/types'
import { coverUrl, programStats } from '../lib/courses'
import { CourseCover } from './components/CourseCover'
import { CourseForm } from './components/CourseForm'
import { ProgramTree } from './components/ProgramTree'

function TransferDialog({ course, onClose }: { course: CourseCard; onClose: () => void }) {
  const { t } = useTranslation()
  const [transfer, { isLoading }] = useTransferCourseMutation()
  const [error, setError] = useState('')
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    const ok = await submitForm(
      () => transfer(course.id).unwrap(),
      err => {
        // одноимённый курс уже в каталоге центра — пояснение в окне, а не тостом
        if (!isApiError(err) || !err.fields.title) return false
        setError(`${err.message}. ${err.fields.title}`)
        return true
      },
      t('common.saveError'),
    )
    if (ok) {
      toast.success(t('teacher.courses.transfer.done'))
      onClose()
    }
  }
  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={t('teacher.courses.transfer.title')} text={t('teacher.courses.transfer.text', { name: course.title })}>
      <form onSubmit={submit} className="flex flex-col gap-3">
        {error && (
          <p role="alert" className="rounded-xl bg-rose-50 px-3 py-2 text-xs text-rose-700">
            {error}
          </p>
        )}
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('teacher.courses.transfer.submit')} />
      </form>
    </FormDialog>
  )
}

export function CourseView() {
  const { t } = useTranslation()
  const id = Number(useParams().id)
  const q = useCourseQuery(id, { skip: !Number.isFinite(id) })
  const [dialog, setDialog] = useState<'edit' | 'transfer' | null>(null)
  const personal = q.data?.kind === 'personal'

  const back = (
    <Link to={personal || !q.data ? '/teacher/materials' : '/teacher/materials?tab=catalog'} className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline">
      <ChevronLeft className="size-4" aria-hidden />
      {t('teacher.courses.back')}
    </Link>
  )
  if (q.error && !q.data)
    return (
      <div className="flex flex-col gap-4">
        {back}
        <Panel>
          {isApiError(q.error) && (q.error.status === 403 || q.error.status === 404) ? (
            <p className="py-10 text-center text-sm text-slate-500">{t('teacher.courses.unavailable')}</p>
          ) : (
            <QueryError error={q.error} onRetry={() => q.refetch()} />
          )}
        </Panel>
      </div>
    )
  if (!q.data)
    return (
      <div className="flex flex-col gap-4" aria-busy>
        {back}
        <div className="h-40 animate-pulse rounded-2xl bg-white/70" />
      </div>
    )

  const { course, content, canEdit } = q.data
  const stats = programStats(content)
  return (
    <div className="flex flex-col gap-4">
      {back}
      <Panel className="overflow-hidden">
        {coverUrl(course.cover) && <CourseCover cover={course.cover} className="h-36 w-full sm:h-44" />}
        <div className="p-4 sm:p-5">
          <div className="flex flex-wrap items-start justify-between gap-2">
            <h1 className="text-lg font-extrabold text-heading">{course.title}</h1>
            <StatusBadge tone={personal ? 'indigo' : 'slate'}>{personal ? t('teacher.courses.kind.personal') : t('teacher.courses.kind.center')}</StatusBadge>
          </div>
          <p className="mt-0.5 text-xs text-slate-600">{course.direction}</p>
          {course.description && <p className="mt-2 text-sm whitespace-pre-line text-slate-700">{course.description}</p>}
          <p className="mt-2 text-[11px] text-slate-500">{t('teacher.courses.stats', stats)}</p>
          {canEdit && (
            <div className="mt-3 flex flex-col gap-2 sm:flex-row">
              <Button variant="outline" onClick={() => setDialog('edit')}>
                <Pencil className="size-4" aria-hidden />
                {t('teacher.courses.edit')}
              </Button>
              <Button variant="outline" onClick={() => setDialog('transfer')}>
                <Send className="size-4" aria-hidden />
                {t('teacher.courses.transfer.action')}
              </Button>
            </div>
          )}
          {!canEdit && <p className="mt-3 text-[11px] text-slate-500">{t('teacher.courses.readOnly')}</p>}
        </div>
      </Panel>
      <ProgramTree courseId={course.id} content={content} canEdit={canEdit} />
      {dialog === 'edit' && <CourseForm course={course} onClose={() => setDialog(null)} />}
      {dialog === 'transfer' && <TransferDialog course={course} onClose={() => setDialog(null)} />}
    </div>
  )
}
