/* «Филиалы и каталог» (PLT-MOD-040, PLT-MOD-050): центр отправляет карточки филиалов на публикацию в каталоге
   и видит решение модерации. Число заявок ограничено лимитом филиалов тарифа (BR-018). */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Page } from '@/global/components/Page'
import { Panel } from '@/global/components/Panel'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { useGetBranchesQuery } from './api/branchesApi'
import type { BranchRequest } from './api/types'
import { BranchFormDialog } from './components/BranchFormDialog'
import { Steps } from './components/Steps'
import { Header } from './Header'
import { Table } from './Table'

export function Branches() {
  const { t } = useTranslation()
  const { center } = useCabinet()
  const query = useGetBranchesQuery(center?.id ?? 0, { skip: !center })
  const data = query.data
  const [open, setOpen] = useState<BranchRequest | 'new' | null>(null)

  return (
    <Page title={t('branches.title')} subtitle={t('branches.subtitle')} actions={<Header data={data} onAdd={() => setOpen('new')} />}>
      <Steps />
      <Panel className="flex min-h-80 flex-col overflow-hidden" aria-labelledby="branches-requests">
        <div className="border-b border-slate-100 px-4 py-4 sm:px-6">
          <h2 id="branches-requests" className="text-sm font-bold text-heading">
            {t('branches.requests')}
          </h2>
          {data && <p className="mt-0.5 text-[11px] text-slate-500">{t('branches.usage', { plan: data.meta.plan, used: data.meta.used, limit: data.meta.limit })}</p>}
        </div>
        <Table data={data} error={query.error} onRetry={query.refetch} onOpen={setOpen} />
      </Panel>
      {center && <BranchFormDialog target={open} centerId={center.id} defaults={{ city: center.city, phone: '' }} cities={data?.cities ?? []} onClose={() => setOpen(null)} />}
    </Page>
  )
}
