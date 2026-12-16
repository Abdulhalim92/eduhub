/* Каркас страницы: заголовок, подзаголовок, кнопки справа и блоки страницы с одинаковым отступом между ними.
   Страница собирается из блоков: <Page title="Главная" actions={…}> <Kpi /> <Table /> </Page>. */
import type { ReactNode } from 'react'
import { PageHeader } from './PageHeader'

type PageProps = {
  title: string
  subtitle?: string
  /** Главные действия страницы справа от заголовка (например, «Подключить центр»). */
  actions?: ReactNode
  children: ReactNode
}

export function Page({ title, subtitle, actions, children }: PageProps) {
  return (
    <div className="flex flex-col gap-6">
      <PageHeader title={title} subtitle={subtitle} actions={actions} />
      {children}
    </div>
  )
}
