/* Четыре плитки страницы центра: баланс на платформе, подписка, SMS, активность за неделю. */
import { CalendarDays, ChartLine, MessageSquare, Wallet, type LucideIcon } from 'lucide-react'
import type { ReactNode } from 'react'
import { useTranslation } from 'react-i18next'
import { Panel } from '@/global/components/Panel'
import type { CenterDto } from '@/features/centers/api/types'
import { formatMoney, formatNumber } from '@/lib/format'
import { cn } from '@/lib/utils'

export function CenterTiles({ c, onFinance }: { c: CenterDto; onFinance: () => void }) {
  const { t } = useTranslation()
  const expired = c.expiresIn !== null && c.expiresIn < 0
  return (
    <div className="grid grid-cols-1 gap-3 sm:grid-cols-2 sm:gap-4 xl:grid-cols-4">
      <Tile
        icon={Wallet}
        label={t('centerPage.tiles.balance')}
        value={formatMoney(c.balance)}
        valueClassName={c.balance < 0 ? 'text-rose-600' : undefined}
        sub={t('centerPage.tiles.available', { value: formatMoney(c.available) })}
        action={
          <button type="button" onClick={onFinance} className="text-[11px] font-semibold text-brand hover:underline">
            {t('centerPage.tiles.history')}
          </button>
        }
      />
      <Tile
        icon={CalendarDays}
        label={t('centerPage.tiles.subscription')}
        value={
          c.expiresIn === null
            ? t('centerPage.tiles.noExpiry')
            : expired
              ? t('centerPage.tiles.overdue', { count: -c.expiresIn })
              : t('centerPage.tiles.days', { count: c.expiresIn })
        }
        valueClassName={expired ? 'text-rose-600' : c.isExpiring ? 'text-amber-600' : undefined}
        sub={c.monthlyPrice ? t('centerPage.tiles.planPrice', { plan: c.plan, price: formatMoney(c.monthlyPrice) }) : t('centerPage.tiles.planFree', { plan: c.plan })}
      />
      <Tile
        icon={MessageSquare}
        label={t('centerPage.tiles.sms')}
        value={t('centerPage.tiles.smsValue', { value: formatNumber(c.smsBalance) })}
        valueClassName={c.smsBalance ? undefined : 'text-slate-400'}
        sub={c.smsBalance ? t('centerPage.tiles.smsSub') : t('centerPage.tiles.smsNone')}
      />
      <Tile icon={ChartLine} label={t('centerPage.tiles.activity')} value={t('center.lessons', { count: c.lessons7d })} sub={t('centerPage.tiles.activitySub')} />
    </div>
  )
}

function Tile({ icon: Icon, label, value, sub, valueClassName, action }: { icon: LucideIcon; label: string; value: string; sub: string; valueClassName?: string; action?: ReactNode }) {
  return (
    <Panel className="p-4 sm:p-5">
      <div className="flex items-center gap-2.5">
        <span className="grid size-8 place-items-center rounded-lg bg-brand-subtle text-brand" aria-hidden>
          <Icon className="size-4" />
        </span>
        <span className="text-xs font-medium text-slate-500">{label}</span>
      </div>
      <div className={cn('mt-3 text-xl leading-tight font-extrabold text-heading tabular-nums sm:text-2xl', valueClassName)}>{value}</div>
      <div className="mt-1 flex items-baseline justify-between gap-2 text-[11px] text-slate-500 sm:text-xs">
        <span>{sub}</span>
        {action}
      </div>
    </Panel>
  )
}
