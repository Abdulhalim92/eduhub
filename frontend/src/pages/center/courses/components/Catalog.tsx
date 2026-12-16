/* «Каталог»: опубликованные курсы платформы с ценой и описанием; заявка — на курс, которого у центра нет и по которому нет открытой заявки. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatMoney } from '@/lib/format'
import { useGetCatalogQuery } from '../api/coursesApi'
import type { CatalogCourse } from '../api/types'
import { CourseTile, TileGrid } from './CourseTile'
import { RequestDialog } from './RequestDialog'

export function Catalog({ centerId }: { centerId: number }) {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const { data: catalog, error, refetch } = useGetCatalogQuery(centerId)
  const data = catalog?.items
  const [asking, setAsking] = useState<CatalogCourse | null>(null)
  if (error && !data) return <Panel><QueryError error={error} onRetry={() => refetch()} /></Panel>
  if (!data) return <div className="h-48 animate-pulse rounded-2xl bg-slate-100" aria-busy />
  if (!data.length) return <Panel className="py-14 text-center text-xs text-slate-500">{t('centerCourses.catalog.empty')}</Panel>
  return (
    <>
      <TileGrid>
        {data.map(c => (
          <CourseTile
            key={c.id}
            title={c.title}
            cover={c.cover}
            sub={
              <>
                <span className="block">{c.direction} · {t('centerCourses.methods.lessons', { count: c.lessons })}</span>
                <span className="mt-1 line-clamp-2 block">{c.description}</span>
              </>
            }
          >
            <div className="flex items-center justify-between gap-2">
              <span className="font-bold text-heading tabular-nums">{formatMoney(c.price)}</span>
              {c.state === 'available' ? (
                center?.status === 'active' && (
                  <Button size="sm" onClick={() => setAsking(c)}>
                    {t('centerCourses.catalog.ask')}
                  </Button>
                )
              ) : (
                <StatusBadge tone={c.state === 'owned' ? 'emerald' : 'amber'}>{t(`centerCourses.catalog.states.${c.state}`)}</StatusBadge>
              )}
            </div>
          </CourseTile>
        ))}
      </TileGrid>
      <RequestDialog course={asking} centerId={centerId} onClose={() => setAsking(null)} />
    </>
  )
}
