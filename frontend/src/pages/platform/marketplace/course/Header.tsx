/* Действия в шапке курса: опубликовать или снять с публикации, цена, передать центру, изменить данные (PLT-MKT-020). */
import { Gift, Pencil, Rocket, Tag, EyeOff } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { useGetCoursesQuery, usePublishCourseMutation } from '../api/marketplaceApi'
import { PriceDialog, UnpublishDialog } from '../components/CourseDialogs'
import { useUpdateCourseMutation } from '@/features/course/api/courseApi'
import { EditCourseDialog } from '@/features/course/dialogs'
import { useGrantCourseMutation } from './api/courseApi'
import type { CourseView } from './api/types'
import { GrantDialog } from './components/dialogs'

export function Header({ view }: { view: CourseView }) {
  const { t } = useTranslation()
  const c = view.course
  const directions = useGetCoursesQuery({ q: '', direction: 'all', status: 'all' }).data?.directions ?? []
  const [publishCourse, { isLoading: publishing }] = usePublishCourseMutation()
  const [updateCourse, { isLoading: updating }] = useUpdateCourseMutation()
  const [grantCourse, { isLoading: granting }] = useGrantCourseMutation()
  const [open, setOpen] = useState<'price' | 'unpublish' | 'grant' | 'edit' | null>(null)
  const close = () => setOpen(null)

  const publish = () =>
    publishCourse(c.id)
      .unwrap()
      .then(
        () => toast.success(t('marketplace.published', { title: c.title })),
        e => toast.error(errorMessage(e, t('common.saveError'))),
      )

  return (
    <div className="flex flex-wrap gap-2">
      {c.status === 'published' ? (
        <Button variant="outline" onClick={() => setOpen('unpublish')}>
          <EyeOff aria-hidden />
          {t('marketplace.unpublish')}
        </Button>
      ) : (
        <Button onClick={publish} disabled={publishing}>
          <Rocket aria-hidden />
          {t('marketplace.publish')}
        </Button>
      )}
      <Button variant="outline" onClick={() => setOpen('price')}>
        <Tag aria-hidden />
        {t('marketplace.changePrice')}
      </Button>
      {c.status === 'published' && (
        <Button variant="outline" onClick={() => setOpen('grant')}>
          <Gift aria-hidden />
          {t('course.grant.open')}
        </Button>
      )}
      <Button variant="outline" onClick={() => setOpen('edit')}>
        <Pencil aria-hidden />
        {t('course.edit.open')}
      </Button>

      <PriceDialog course={open === 'price' ? c : null} onClose={close} />
      <UnpublishDialog course={open === 'unpublish' ? c : null} onClose={close} />
      <GrantDialog
        course={c}
        open={open === 'grant'}
        busy={granting}
        onClose={close}
        onSave={v => grantCourse({ courseId: c.id, ...v }).unwrap().then(() => toast.success(t(`course.grant.done.${v.mode}`, { title: c.title })))}
      />
      <EditCourseDialog
        course={c}
        directions={directions}
        open={open === 'edit'}
        busy={updating}
        onClose={close}
        onSave={v => updateCourse({ id: c.id, ...v }).unwrap().then(() => toast.success(t('course.edit.saved')))}
      />
    </div>
  )
}
