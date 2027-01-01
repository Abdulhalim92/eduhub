/* Подтверждение обмена баллов на награду (BR-055): баллы списываются сразу, заказ ждёт выдачи в центре; до выдачи центр
   может отменить заказ с причиной — тогда баллы вернутся. Ключ идемпотентности живёт, пока открыт диалог: повтор после
   сетевой ошибки не создаст второй заказ. «Награда закончилась» и «Недостаточно баллов» — тостом, каталог обновляется. */
import { type FormEvent } from 'react'
import { useTranslation } from 'react-i18next'
import { toast } from 'sonner'
import { errorMessage } from '@/api/errors'
import { FormDialog, FormFooter } from '@/global/components/FormDialog'
import { formatNumber } from '@/lib/format'
import { useIdempotencyKey } from '@/lib/idempotency'
import type { RewardItem } from './types'

export type Redeem = { redeem: (rid: number, idempotencyKey: string) => Promise<unknown>; busy: boolean }

export function RedeemDialog({ item, balance, redeem, onClose, onDone }: { item: RewardItem; balance: number; redeem: Redeem; onClose: () => void; onDone: () => void }) {
  const { t } = useTranslation()
  const idem = useIdempotencyKey()

  const submit = async (e: FormEvent) => {
    e.preventDefault()
    try {
      await redeem.redeem(item.id, idem.key)
      idem.renew()
      toast.success(t('rewards.redeemed', { name: item.name }))
      onDone()
    } catch (err) {
      toast.error(errorMessage(err, t('rewards.redeemError')))
      onClose()
    }
  }

  return (
    <FormDialog
      open
      busy={redeem.busy}
      onClose={onClose}
      title={t('rewards.confirmTitle', { name: item.name })}
      text={t('rewards.confirmText', { price: formatNumber(item.price), after: formatNumber(balance - item.price) })}
    >
      <form onSubmit={submit} className="flex flex-col gap-4">
        <p className="rounded-xl bg-slate-50 px-3 py-2 text-[11px] text-slate-600">{t('rewards.confirmNote')}</p>
        <FormFooter busy={redeem.busy} onCancel={onClose} submit={t('rewards.redeem')} busyLabel={t('rewards.redeeming')} />
      </form>
    </FormDialog>
  )
}
