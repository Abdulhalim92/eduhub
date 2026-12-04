/* Баланс на платформе (со статусом), доступно к расходу, овердрафт, остаток SMS. Признаки — из DTO (BR-005, BR-019). */
import { useTranslation } from 'react-i18next'
import { StatTile } from '@/components/StatTile'
import type { CenterDto } from '@/features/centers/api/types'
import { formatMoney, formatNumber } from '@/lib/format'

export function Tiles({ c }: { c: CenterDto }) {
  const { t } = useTranslation()
  return (
    <div className="grid grid-cols-2 gap-3 sm:gap-4 lg:grid-cols-4">
      <StatTile
        label={t('balance.tiles.balance')}
        value={formatMoney(c.balance)}
        sub={t(`profile.balance.status.${c.financeStatus}`)}
        valueClassName={c.balance < 0 ? 'text-rose-600' : undefined}
        subClassName={c.financeStatus === 'ok' ? 'text-emerald-700' : c.financeStatus === 'critical' ? 'text-rose-600' : 'text-amber-700'}
      />
      <StatTile label={t('balance.tiles.available')} value={formatMoney(c.available)} sub={t('balance.tiles.availableSub')} />
      <StatTile
        label={t('balance.tiles.overdraft')}
        value={formatMoney(c.overdraftLimit)}
        sub={c.overdraftLimit ? t('balance.tiles.overdraftUsed', { amount: formatMoney(c.overdraftUsed) }) : t('balance.tiles.overdraftNone')}
      />
      <StatTile label={t('balance.tiles.sms')} value={formatNumber(c.smsBalance)} sub={t('balance.tiles.smsSub')} />
    </div>
  )
}
