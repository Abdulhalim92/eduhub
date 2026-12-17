/* Запросы центров на пополнение баланса (CTR-STL-010, Q-018): ожидающие запросы, «Пополнить…» открывает пополнение баланса
   (PLT-BAL-030, деньги уже поступили вне системы), «Закрыть запрос» — после пополнения. Панель скрыта, если запросов нет. */
import { useState } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Panel } from '@/global/components/Panel'
import { AlertDialog, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from '@/components/ui/alert-dialog'
import { Button } from '@/components/ui/button'
import type { TopUpRequestDto } from '@/features/finance/api/types'
import { useFinanceUi } from '@/features/finance/use-finance-ui'
import { formatDateTime, formatMoney } from '@/lib/format'
import { useLazyGetCentersQuery } from '@/pages/platform/centers/api/centersApi'
import { useGetTopUpRequestsQuery, useResolveTopUpRequestMutation } from '../api/invoicesApi'

export function TopUpRequests() {
  const { t } = useTranslation()
  const { data: items } = useGetTopUpRequestsQuery('pending')
  const finance = useFinanceUi()
  const [closing, setClosing] = useState<TopUpRequestDto | null>(null)
  const [resolve, { isLoading }] = useResolveTopUpRequestMutation()
  // пополнению нужен центр с текущим балансом: ищем его в реестре по названию при нажатии
  const [findCenters, { isFetching: finding }] = useLazyGetCentersQuery()

  if (!items?.length) return null

  const topUp = async (r: TopUpRequestDto) => {
    try {
      const found = await findCenters({ q: r.centerName, page: 1, pageSize: 10 }).unwrap()
      const center = found.items.find(c => c.id === r.centerId)
      if (center) finance.openTopUp(center)
      else toast.error(t('invoices.requests.notFound', { name: r.centerName }))
    } catch (e) {
      toast.error(errorMessage(e, t('common.loadError')))
    }
  }

  const confirm = async () => {
    if (!closing) return
    try {
      await resolve({ id: closing.id, centerId: closing.centerId }).unwrap()
      toast.success(t('invoices.requests.closed', { name: closing.centerName }))
      setClosing(null)
    } catch (e) {
      toast.error(errorMessage(e, t('common.saveError')))
    }
  }

  return (
    <Panel className="flex flex-col gap-1 p-5 sm:p-6" aria-labelledby="topup-requests-title">
      <div className="flex items-center justify-between">
        <h2 id="topup-requests-title" className="text-sm font-bold text-heading">
          {t('invoices.requests.title')}
        </h2>
        <span className="text-xs text-slate-500">{items.length}</span>
      </div>
      <ul className="divide-y divide-slate-100">
        {items.map(r => (
          <li key={r.id} className="flex flex-wrap items-center justify-between gap-3 py-3" aria-label={r.centerName}>
            <div className="min-w-0">
              <div className="text-xs font-bold text-heading">{r.centerName}</div>
              <div className="mt-0.5 text-[11px] text-slate-400">
                {formatDateTime(r.createdAt)}
                {r.note && ` · ${r.note}`}
              </div>
            </div>
            <div className="flex flex-wrap items-center gap-3">
              <span className="text-sm font-extrabold text-heading tabular-nums">{formatMoney(r.amount)}</span>
              <Button size="sm" variant="outline" disabled={finding} onClick={() => topUp(r)}>
                {t('invoices.requests.topUp')}
              </Button>
              <Button size="sm" variant="outline" onClick={() => setClosing(r)}>
                {t('invoices.requests.close')}
              </Button>
            </div>
          </li>
        ))}
      </ul>
      <p className="mt-2 text-[11px] text-slate-400">{t('invoices.requests.note')}</p>
      {finance.ui}
      <AlertDialog open={!!closing} onOpenChange={o => !o && !isLoading && setClosing(null)}>
        <AlertDialogContent className="[--dialog-p:--spacing(6)]">
          {closing && (
            <>
              <AlertDialogHeader>
                <AlertDialogTitle>{t('invoices.requests.closeTitle')}</AlertDialogTitle>
                <AlertDialogDescription>{t('invoices.requests.closeText', { name: closing.centerName, amount: formatMoney(closing.amount) })}</AlertDialogDescription>
              </AlertDialogHeader>
              <AlertDialogFooter>
                <AlertDialogCancel disabled={isLoading}>{t('common.cancel')}</AlertDialogCancel>
                <Button onClick={confirm} disabled={isLoading}>
                  {isLoading ? t('invoices.requests.closing') : t('invoices.requests.close')}
                </Button>
              </AlertDialogFooter>
            </>
          )}
        </AlertDialogContent>
      </AlertDialog>
    </Panel>
  )
}
