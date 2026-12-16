/* Баланс на платформе, доступно к расходу (считает сервер), остаток SMS. Овердрафт отключён (Q-002): списание ниже нуля запрещено. */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/global/components/StatTile'
import { formatMoney, formatNumber } from '@/lib/format'

export function Tiles({ balance, available, sms }: { balance: number; available: number; sms: number }) {
  const { t } = useTranslation()
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-3">
      <StatTile label={t('balance.tiles.balance')} value={formatMoney(balance)} sub={t('balance.tiles.balanceSub')} valueClassName={balance < 0 ? 'text-rose-600' : undefined} />
      <StatTile label={t('balance.tiles.available')} value={formatMoney(available)} sub={t('balance.tiles.availableSub')} />
      <StatTile label={t('balance.tiles.sms')} value={formatNumber(sms)} sub={t('balance.tiles.smsSub')} />
    </div>
  )
}
