/* Сетка курсов: по 9 на странице; меню карточки — открыть, цена, публикация или снятие с публикации. */
import { Eye, EyeOff, Rocket, Tag } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { ListEmpty } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import type { RowAction } from '@/global/components/RowActions'
import { usePublishCourseMutation } from './api/marketplaceApi'
import type { Course } from './api/types'
import { CourseCard } from './components/CourseCard'
import { courseUrl } from './course-url'
import { PriceDialog, UnpublishDialog } from './components/CourseDialogs'
import { PAGE, useCourses, type MarketplaceFilters } from './use-marketplace-filters'

export function Grid({ filters: f }: { filters: MarketplaceFilters }) {
  const { t } = useTranslation()
  const navigate = useNavigate()
  const { query, page } = useCourses(f)
  const [publishCourse] = usePublishCourseMutation()
  const [priceOf, setPriceOf] = useState<Course | null>(null)
  const [unpublishOf, setUnpublishOf] = useState<Course | null>(null)

  const publish = (c: Course) =>
    publishCourse(c.id)
      .unwrap()
      .then(
        () => toast.success(t('marketplace.published', { title: c.title })),
        // нет уроков или цены — сервер перечисляет недостающее (BR-013)
        e => toast.error(errorMessage(e, t('common.saveError'))),
      )

  const actions = (c: Course): RowAction[] => [
    { label: t('marketplace.open'), hint: t('marketplace.openHint'), icon: Eye, onSelect: () => navigate(courseUrl(c)) },
    { label: t('marketplace.changePrice'), hint: t('marketplace.changePriceHint'), icon: Tag, onSelect: () => setPriceOf(c) },
    c.status === 'published'
      ? { label: t('marketplace.unpublish'), hint: t('marketplace.unpublishHint'), icon: EyeOff, onSelect: () => setUnpublishOf(c) }
      : { label: t('marketplace.publish'), hint: t('marketplace.publishHint'), icon: Rocket, onSelect: () => publish(c) },
  ]

  if (query.error && !query.data)
    return (
      <Panel>
        <QueryError error={query.error} onRetry={() => query.refetch()} />
      </Panel>
    )
  return (
    <>
      {!query.data ? (
        <ul className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-3" aria-busy>
          {Array.from({ length: 6 }, (_, i) => (
            <li key={i} className="h-72 animate-pulse rounded-2xl bg-slate-100" />
          ))}
        </ul>
      ) : page.items.length ? (
        <ul className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-3">
          {page.items.map(c => (
            <CourseCard key={c.id} c={c} actions={actions(c)} />
          ))}
        </ul>
      ) : (
        <Panel>
          <ListEmpty text={t('marketplace.empty')} onReset={f.isFiltered() ? () => f.reset() : undefined} />
        </Panel>
      )}
      {query.data && page.total > PAGE && (
        <Panel className="overflow-hidden">
          <Pager page={page.page} total={page.total} pageSize={PAGE} onPage={f.setPage} />
        </Panel>
      )}
      <PriceDialog course={priceOf} onClose={() => setPriceOf(null)} />
      <UnpublishDialog course={unpublishOf} onClose={() => setUnpublishOf(null)} />
    </>
  )
}
