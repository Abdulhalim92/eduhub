/* «Магазин методик» (PLT-MKT-010): каталог курсов платформы — плитки, фильтры, карточки. Собственные курсы центров сюда не входят (BR-016). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Tiles } from './components/Tiles'
import { Filters } from './Filters'
import { Grid } from './Grid'
import { Header } from './Header'
import { useMarketplaceFilters } from './use-marketplace-filters'

export function Marketplace() {
  const { t } = useTranslation()
  const filters = useMarketplaceFilters()
  return (
    <Page title={t('marketplace.title')} subtitle={t('marketplace.subtitle')} actions={<Header filters={filters} />}>
      <Tiles filters={filters} />
      <Filters filters={filters} />
      <Grid filters={filters} />
    </Page>
  )
}
