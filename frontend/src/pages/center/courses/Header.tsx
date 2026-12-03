/* «Создать курс» — собственный курс центра (у действующего центра). Направления — из курсов, которые видит центр:
   отдельного справочника направлений для кабинета сервер пока не даёт. */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useGetCenterCoursesQuery } from '@/features/cabinet/api/cabinetApi'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetCatalogQuery } from './api/coursesApi'
import { CreateOwnDialog } from './components/CreateOwnDialog'

export function Header() {
  const { t } = useTranslation()
  const { center, search } = useCabinet()
  const [open, setOpen] = useState(false)
  const catalog = useGetCatalogQuery(center?.id ?? 0, { skip: !center }).data ?? []
  const mine = useGetCenterCoursesQuery(center?.id ?? 0, { skip: !center }).data
  if (!center || center.status !== 'active') return null
  const directions = [...new Set([...catalog, ...(mine?.items.map(a => a.course!) ?? []), ...(mine?.own ?? [])].map(c => c.direction))].sort((a, b) => a.localeCompare(b, 'ru'))
  return (
    <>
      <Button size="lg" onClick={() => setOpen(true)}>
        <Plus aria-hidden />
        {t('centerCourses.own.create')}
      </Button>
      <CreateOwnDialog open={open} centerId={center.id} search={search} directions={directions} onClose={() => setOpen(false)} />
    </>
  )
}
