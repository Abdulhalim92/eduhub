/* «Создать курс» — собственный курс центра (у действующего центра). Направления — справочник из каталога платформы. */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Button } from '@/components/ui/button'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetCatalogQuery } from './api/coursesApi'
import { CreateOwnDialog } from './components/CreateOwnDialog'

export function Header() {
  const { t } = useTranslation()
  const { center, search } = useCabinet()
  const [open, setOpen] = useState(false)
  const directions = useGetCatalogQuery(center?.id ?? 0, { skip: !center }).data?.directions ?? []
  if (!center || center.status !== 'active') return null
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
