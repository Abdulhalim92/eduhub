/* Курс группы (BR-042, BR-043): ссылка на прикреплённый курс, «Прикрепить» / «Заменить» (свой курс или курс каталога центра,
   по выбору — скопировать ДЗ курса в группу) и «Открепить» (материалы скрываются от группы, ничего не удаляется). */
import { BookOpen } from 'lucide-react'
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { toast } from 'sonner'
import { Button } from '@/components/ui/button'
import { Field } from '@/global/components/Field'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { Select } from '@/global/components/Select'
import { submitForm } from '@/lib/submit-form'
import { useAttachCourseMutation, useCenterCatalogQuery, useDetachCourseMutation, useMyCoursesQuery } from '../../api/teacherApi'
import type { TeacherGroup } from '../../api/types'

function AttachDialog({ group, onClose }: { group: TeacherGroup; onClose: () => void }) {
  const { t } = useTranslation()
  const mine = useMyCoursesQuery()
  const catalog = useCenterCatalogQuery()
  const [courseId, setCourseId] = useState(group.courseId ? String(group.courseId) : '')
  const [copyHomework, setCopyHomework] = useState(false)
  const [error, setError] = useState('')
  const [attach, { isLoading }] = useAttachCourseMutation()
  const options = [
    ...(mine.data ?? []).map(c => ({ id: c.id, label: `${c.title} · ${t('teacher.courses.kind.personal')}` })),
    ...(catalog.data ?? []).map(c => ({ id: c.id, label: `${c.title} · ${t('teacher.courses.kind.center')}` })),
  ]
  const loading = !mine.data || !catalog.data

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    if (!courseId) return setError(t('teacher.groupCourse.pick'))
    const ok = await submitForm(() => attach({ groupId: group.id, courseId: Number(courseId), copyHomework }).unwrap(), () => false, t('common.saveError'))
    if (ok) {
      toast.success(group.courseId ? t('teacher.groupCourse.replaced') : t('teacher.groupCourse.attached'))
      onClose()
    }
  }

  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={group.courseId ? t('teacher.groupCourse.replaceTitle') : t('teacher.groupCourse.attachTitle')} text={group.name}>
      <form onSubmit={submit} className="flex flex-col gap-4" noValidate>
        <Field label={t('teacher.groupCourse.course')} htmlFor="group-course" required error={error}>
          <Select
            id="group-course"
            value={courseId}
            onChange={v => {
              setCourseId(v)
              setError('')
            }}
            placeholder={loading ? t('teacher.groupCourse.loading') : t('teacher.groupCourse.pick')}
            disabled={loading}
            size="md"
          >
            {options.map(o => (
              <option key={o.id} value={String(o.id)}>
                {o.label}
              </option>
            ))}
          </Select>
        </Field>
        {!loading && options.length === 0 && <p className="text-xs text-slate-500">{t('teacher.groupCourse.noOptions')}</p>}
        <label className="flex items-start gap-2 text-xs font-medium text-heading">
          <input type="checkbox" checked={copyHomework} onChange={e => setCopyHomework(e.target.checked)} className="mt-0.5 size-4 accent-brand" />
          <span>
            {t('teacher.groupCourse.copyHomework')}
            <span className="block font-normal text-slate-500">{t('teacher.groupCourse.copyHomeworkHint')}</span>
          </span>
        </label>
        <FormFooter busy={isLoading} onCancel={onClose} submit={group.courseId ? t('teacher.groupCourse.replace') : t('teacher.groupCourse.attach')} />
      </form>
    </FormDialog>
  )
}

function DetachDialog({ group, onClose }: { group: TeacherGroup; onClose: () => void }) {
  const { t } = useTranslation()
  const [detach, { isLoading }] = useDetachCourseMutation()
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    if (await submitForm(() => detach(group.id).unwrap(), () => false, t('common.saveError'))) {
      toast.success(t('teacher.groupCourse.detached'))
      onClose()
    }
  }
  return (
    <FormDialog open busy={isLoading} onClose={onClose} title={t('teacher.groupCourse.detachTitle')} text={t('teacher.groupCourse.detachText', { name: group.courseTitle })}>
      <form onSubmit={submit}>
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('teacher.groupCourse.detach')} danger />
      </form>
    </FormDialog>
  )
}

export function GroupCourse({ group }: { group: TeacherGroup }) {
  const { t } = useTranslation()
  const [dialog, setDialog] = useState<'attach' | 'detach' | null>(null)
  return (
    <div className="mt-3 flex flex-wrap items-center gap-2">
      {group.courseId && (
        <Button asChild variant="outline" size="sm">
          <Link to={`/teacher/materials/courses/${group.courseId}`}>
            <BookOpen className="size-4" aria-hidden />
            {t('teacher.groupCourse.open')}
          </Link>
        </Button>
      )}
      <Button variant="outline" size="sm" onClick={() => setDialog('attach')}>
        {group.courseId ? t('teacher.groupCourse.replace') : t('teacher.groupCourse.attach')}
      </Button>
      {group.courseId && (
        <Button variant="ghost" size="sm" className="text-rose-600 hover:text-rose-700" onClick={() => setDialog('detach')}>
          {t('teacher.groupCourse.detach')}
        </Button>
      )}
      {dialog === 'attach' && <AttachDialog group={group} onClose={() => setDialog(null)} />}
      {dialog === 'detach' && <DetachDialog group={group} onClose={() => setDialog(null)} />}
    </div>
  )
}
