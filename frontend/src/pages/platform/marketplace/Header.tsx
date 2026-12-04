/* «Создать курс»: черновик, после создания — страница курса для наполнения (PLT-MKT-040). */
import { Plus } from 'lucide-react'
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { useNavigate } from 'react-router'
import { Button } from '@/components/ui/button'
import { courseUrl } from './course-url'
import { CreateCourseDialog } from './components/CourseDialogs'
import { useCourses, type MarketplaceFilters } from './use-marketplace-filters'

export function Header({ filters }: { filters: MarketplaceFilters }) {
  const { t } = useTranslation()
  const directions = useCourses(filters).query.data?.directions ?? []
  const navigate = useNavigate()
  const [open, setOpen] = useState(false)
  return (
    <>
      <Button size="lg" onClick={() => setOpen(true)}>
        <Plus aria-hidden />
        {t('marketplace.create')}
      </Button>
      <CreateCourseDialog
        open={open}
        directions={directions}
        onClose={() => setOpen(false)}
        onCreated={c => {
          setOpen(false)
          navigate(courseUrl(c))
        }}
      />
    </>
  )
}
