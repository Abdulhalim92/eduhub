/* «Главная» платформы (PLT-DSH-010): показатели, очереди «Требует внимания», активность центров.
   График динамики подключений скрыт: у сервера нет данных для него (Q-038). */
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { AttentionWidget } from './components/AttentionWidget'
import { KpiTiles } from './components/KpiTiles'
import { Header } from './Header'
import { Table } from './Table'

export function Home() {
  const { t } = useTranslation()
  return (
    <Page title={t('screens.platform.home')} subtitle={t('home.subtitle')} actions={<Header />}>
      <KpiTiles />
      <AttentionWidget />
      <Table />
    </Page>
  )
}
