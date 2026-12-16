/* «Материалы и тесты» (PLT-MKT-090): «Мои методики», «Каталог», «Заявки», «Мои курсы». */
import { useTranslation } from 'react-i18next'
import { FilterChip } from '@/global/components/filters'
import { Page } from '@/global/components/Page'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { Catalog } from './components/Catalog'
import { Methods } from './components/Methods'
import { OwnCourses } from './components/OwnCourses'
import { Requests } from './components/Requests'
import { Header } from './Header'
import { TABS, useCoursesTab } from './use-courses-tab'

export function Courses() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const { tab, setTab } = useCoursesTab()
  return (
    <Page title={t('centerCourses.title')} subtitle={t('centerCourses.subtitle')} actions={<Header />}>
      <div className="flex flex-wrap items-center gap-2" role="group" aria-label={t('centerCourses.tabs.label')}>
        {TABS.map(x => (
          <FilterChip key={x} active={tab === x} onClick={() => setTab(x)}>
            {t(`centerCourses.tabs.${x}`)}
          </FilterChip>
        ))}
      </div>
      {center && tab === 'methods' && <Methods centerId={center.id} />}
      {center && tab === 'catalog' && <Catalog centerId={center.id} />}
      {center && tab === 'requests' && <Requests centerId={center.id} />}
      {center && tab === 'own' && <OwnCourses centerId={center.id} />}
    </Page>
  )
}
