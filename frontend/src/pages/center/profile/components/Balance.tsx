/* Баланс на платформе: баланс, доступно к расходу, статус (BR-005, BR-019) и последние операции. Овердрафт отключён (Q-002).
   Только отображение: деньги меняет платформа. Операций в ответе нет — ссылка на раздел «Баланс и счета». */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/global/components/Panel'
import { StatusBadge, type BadgeTone } from '@/global/components/StatusBadge'
import type { CenterDto, FinanceStatus } from '@/features/centers/api/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { cabinetHref } from '@/features/cabinet/cabinet-href'
import { formatDay, formatMoney, formatSignedMoney } from '@/lib/format'
import type { ProfileLedgerItem } from '../api/types'
import { cn } from '@/lib/utils'

const TONE: Record<FinanceStatus, BadgeTone> = { ok: 'emerald', overdraft: 'amber', critical: 'rose' }

export function Balance({ c, ledger }: { c: CenterDto; ledger: ProfileLedgerItem[] | null }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  return (
    <Panel className="flex h-full flex-col gap-5 p-5 sm:p-6" aria-labelledby="balance-title">
      <div className="flex flex-wrap items-start justify-between gap-2">
        <div>
          <div className="text-[11px] font-semibold tracking-wide text-table-head-text uppercase">{t('profile.balance.title')}</div>
          <div id="balance-title" className={cn('mt-1 text-2xl font-extrabold tabular-nums', c.balance < 0 ? 'text-rose-600' : 'text-heading')}>
            {formatMoney(c.balance)}
          </div>
          <div className="mt-0.5 text-xs text-slate-500">{t('profile.balance.availableLine', { value: formatMoney(c.available) })}</div>
        </div>
        <StatusBadge tone={TONE[c.financeStatus]}>{t(`profile.balance.status.${c.financeStatus}`)}</StatusBadge>
      </div>
      <div className="flex flex-1 flex-col border-t border-slate-100 pt-4">
        <div className="mb-2 flex items-center justify-between gap-2">
          <h3 className="text-xs font-semibold text-slate-500">{t('profile.balance.ledger')}</h3>
          <Link to={cabinetHref(search, '/center/balance')} className="text-xs font-semibold text-brand hover:underline">
            {t('profile.balance.all')}
          </Link>
        </div>
        {ledger === null ? (
          <p className="text-xs text-slate-500">
            {t('profile.balance.ledgerElsewhere')}
          </p>
        ) : ledger.length === 0 ? (
          <p className="text-xs text-slate-400">{t('profile.balance.ledgerEmpty')}</p>
        ) : (
          <ul className="flex flex-col divide-y divide-slate-100">
            {ledger.map((e, i) => (
              <li key={`${e.at}-${i}`} className="flex items-start justify-between gap-3 py-2 text-xs first:pt-0">
                <div className="min-w-0">
                  <div className="font-medium text-heading">{t(`finance.types.${e.type}`)}</div>
                  <div className="truncate text-[11px] text-slate-500">
                    {formatDay(e.at)}
                    {e.comment && ` · ${e.comment}`}
                  </div>
                </div>
                <span className={cn('shrink-0 font-semibold tabular-nums', e.amount > 0 ? 'text-emerald-700' : 'text-heading')}>{formatSignedMoney(e.amount)}</span>
              </li>
            ))}
          </ul>
        )}
      </div>
    </Panel>
  )
}

