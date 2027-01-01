/* Заявки о переводе ребёнка (CTR-FIN-065, BR-053): статус, месяц, сумма, номер транзакции, маска карты, дата; причина
   отклонения; отзыв заявки, пока центр не принял решение. Новые сверху, по 10 на странице (страница — с сервера). */
import { useState, type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { Button } from '@/components/ui/button'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { Fact, ListEmpty, ListSkeleton } from '@/global/components/list-states'
import { Pager } from '@/global/components/Pager'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { useChildTransfersQuery, useChildWithdrawTransferMutation } from '../api/parentApi'
import type { TransferRequest } from '../api/types'
import { TRANSFER_TONE } from './payments'

export function Transfers({ sid, page, onPage }: { sid: number; page: number; onPage: (p: number) => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const q = useChildTransfersQuery({ sid, page })
  const [withdrawing, setWithdrawing] = useState<TransferRequest | null>(null)

  return (
    <Panel className="flex min-h-64 flex-col overflow-hidden">
      <p className="border-b border-slate-100 px-4 py-3 text-[11px] text-slate-500 sm:px-6">{t('parent.transfer.listHint')}</p>
      {q.error && !q.data ? (
        <QueryError error={q.error} onRetry={() => q.refetch()} />
      ) : !q.data ? (
        <ListSkeleton cards />
      ) : q.data.items.length === 0 ? (
        <ListEmpty text={q.data.total > 0 ? t('parent.transfer.pageEmpty') : t('parent.transfer.empty')} onReset={q.data.total > 0 ? () => onPage(1) : undefined} />
      ) : (
        <ul className="flex-1 divide-y divide-slate-100">
          {q.data.items.map(r => (
            <li key={r.id} className="flex flex-col gap-3 px-4 py-4 sm:px-6">
              <div className="flex flex-wrap items-start justify-between gap-2">
                <div className="min-w-0">
                  <div className="text-sm font-bold text-heading first-letter:uppercase">{dates.period(r.period)}</div>
                  {r.groupName && <div className="truncate text-[11px] text-slate-500">{r.groupName}</div>}
                </div>
                <StatusBadge tone={TRANSFER_TONE[r.status] ?? 'slate'}>{t(`parent.transfer.status.${r.status}`, { defaultValue: r.status })}</StatusBadge>
              </div>
              <dl className="grid grid-cols-2 gap-3 sm:grid-cols-4">
                <Fact label={t('parent.transfer.sum')}>{formatMoney(r.amount)}</Fact>
                <Fact label={t('parent.transfer.txNo')}>
                  <span className="break-all">{r.txNo}</span>
                </Fact>
                <Fact label={t('parent.transfer.last4')}>•• {r.cardLast4}</Fact>
                <Fact label={t('parent.transfer.date')}>{dates.date(`${r.transferredOn}T00:00:00`)}</Fact>
              </dl>
              {r.status === 'rejected' && r.reason && (
                <p className="rounded-xl bg-rose-50 px-3 py-2 text-xs text-rose-700">{t('parent.transfer.reason', { reason: r.reason })}</p>
              )}
              {r.status === 'pending' && (
                <Button variant="outline" size="lg" className="w-full sm:w-auto sm:self-start" onClick={() => setWithdrawing(r)}>
                  {t('parent.transfer.withdraw')}
                </Button>
              )}
            </li>
          ))}
        </ul>
      )}
      <Pager page={page} total={q.data?.total ?? 0} onPage={onPage} />
      {withdrawing && <WithdrawDialog sid={sid} request={withdrawing} onClose={() => setWithdrawing(null)} />}
    </Panel>
  )
}

function WithdrawDialog({ sid, request, onClose }: { sid: number; request: TransferRequest; onClose: () => void }) {
  const { t } = useTranslation()
  const dates = useDates()
  const [withdraw, { isLoading }] = useChildWithdrawTransferMutation()
  const submit = async (e: FormEvent) => {
    e.preventDefault()
    try {
      await withdraw({ sid, rid: request.id }).unwrap()
      toast.success(t('parent.transfer.withdrawn'))
      onClose()
    } catch (err) {
      toast.error(errorMessage(err, t('parent.transfer.withdrawError')))
      onClose()
    }
  }
  return (
    <FormDialog
      open
      busy={isLoading}
      onClose={onClose}
      title={t('parent.transfer.withdrawTitle')}
      text={t('parent.transfer.withdrawText', { month: dates.period(request.period), amount: formatMoney(request.amount), tx: request.txNo })}
    >
      <form onSubmit={submit}>
        <FormFooter busy={isLoading} onCancel={onClose} submit={t('parent.transfer.withdraw')} busyLabel={t('parent.transfer.withdrawing')} danger />
      </form>
    </FormDialog>
  )
}
