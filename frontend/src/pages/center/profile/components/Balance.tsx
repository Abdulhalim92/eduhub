/* Баланс на платформе: баланс, лимит овердрафта, доступно к расходу, статус (BR-005, BR-019) и последние операции.
   Только отображение: деньги меняет платформа. Операций в ответе нет — ссылка на раздел «Баланс и счета». */
import { useTranslation } from 'react-i18next'
import { Link } from 'react-router'
import { Panel } from '@/components/Panel'
import { StatusBadge, type BadgeTone } from '@/components/StatusBadge'
import type { CenterDto, FinanceStatus } from '@/features/centers/api/types'
import { useCabinet } from '@/features/cabinet/cabinet-context'
import { formatDay, formatMoney, formatSignedMoney } from '@/lib/format'
import type { ProfileLedgerItem } from '../api/types'
import { cn } from '@/lib/utils'

const TONE: Record<FinanceStatus, BadgeTone> = { ok: 'emerald', overdraft: 'amber', critical: 'rose' }

export function Balance({ c, ledger }: { c: CenterDto; ledger: ProfileLedgerItem[] | null }) {
  const { t } = useTranslation()
  const { search } = useCabinet()
  return (
    <Panel className="flex flex-col gap-4 p-5" aria-labelledby="balance-title">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h2 id="balance-title" className="text-sm font-bold text-heading">
          {t('profile.balance.title')}
        </h2>
        <StatusBadge tone={TONE[c.financeStatus]}>{t(`profile.balance.status.${c.financeStatus}`)}</StatusBadge>
      </div>
      <dl className="grid grid-cols-3 gap-3 text-xs">
        <Amount label={t('profile.balance.balance')} value={formatMoney(c.balance)} negative={c.balance < 0} />
        <Amount label={t('profile.balance.overdraft')} value={c.overdraftLimit ? formatMoney(c.overdraftLimit) : t('profile.balance.noOverdraft')} />
        <Amount label={t('profile.balance.available')} value={formatMoney(c.available)} />
      </dl>
      <div className="border-t border-slate-100 pt-3">
        <h3 className="mb-2 text-xs font-semibold text-slate-500">{t('profile.balance.ledger')}</h3>
        {ledger === null ? (
          <p className="text-xs text-slate-500">
            {t('profile.balance.ledgerElsewhere')}{' '}
            <Link to={`/center/balance${search}`} className="font-semibold text-brand hover:underline">
              {t('profile.balance.ledgerLink')}
            </Link>
          </p>
        ) : ledger.length === 0 ? (
          <p className="text-xs text-slate-400">{t('profile.balance.ledgerEmpty')}</p>
        ) : (
          <ul className="flex flex-col gap-2">
            {ledger.map((e, i) => (
              <li key={`${e.at}-${i}`} className="flex items-start justify-between gap-3 text-xs">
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

function Amount({ label, value, negative }: { label: string; value: string; negative?: boolean }) {
  return (
    <div>
      <dt className="text-[11px] text-slate-500">{label}</dt>
      <dd className={cn('mt-1 text-sm font-bold tabular-nums', negative ? 'text-rose-600' : 'text-heading')}>{value}</dd>
    </div>
  )
}
