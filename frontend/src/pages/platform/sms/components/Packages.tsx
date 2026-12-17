/* Каталог пакетов (PLT-SMS-010): размер, цена, описание, продано и скольким центрам; «Изменить» — цена и описание с причиной. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { Button } from '@/components/ui/button'
import type { SmsPackage } from '@/features/sms/api/types'
import { formatMoney, formatNumber } from '@/lib/format'
import { useGetSmsCatalogQuery } from '../api/smsBillingApi'
import { PackageEditDialog } from './PackageEditDialog'

export function Packages() {
  const { t } = useTranslation()
  const { data, error, refetch } = useGetSmsCatalogQuery()
  const [editing, setEditing] = useState<SmsPackage | null>(null)

  if (error && !data)
    return (
      <Panel>
        <QueryError error={error} onRetry={() => refetch()} />
      </Panel>
    )
  return (
    <>
      <ul className="grid grid-cols-1 gap-4 sm:grid-cols-3" aria-label={t('smsBilling.packages')}>
        {!data
          ? Array.from({ length: 3 }, (_, i) => <li key={i} className="h-40 animate-pulse rounded-2xl bg-slate-100" />)
          : data.packages.map(p => (
              <li key={p.id}>
                <article aria-label={t('smsBilling.packageName', { value: formatNumber(p.sms) })} className="flex h-full flex-col gap-2 rounded-2xl border border-slate-200/80 bg-card p-5 shadow-xs">
                  <h2 className="text-sm font-bold text-heading">{t('smsBilling.packageName', { value: formatNumber(p.sms) })}</h2>
                  <div className="text-2xl font-extrabold text-heading tabular-nums">{formatMoney(p.price)}</div>
                  <p className="flex-1 text-xs text-slate-500">{p.description}</p>
                  <p className="text-[11px] text-slate-400">{t('smsBilling.sold', { count: p.sold, centers: p.centers })}</p>
                  <Button variant="outline" size="sm" className="self-start" onClick={() => setEditing(p)}>
                    {t('smsBilling.edit')}
                  </Button>
                </article>
              </li>
            ))}
      </ul>
      <PackageEditDialog pkg={editing} onClose={() => setEditing(null)} />
    </>
  )
}
