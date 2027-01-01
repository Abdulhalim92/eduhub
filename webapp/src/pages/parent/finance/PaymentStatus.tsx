/* Статус онлайн-оплаты (CTR-FIN-060): /parent/finance/payments/:iid?child=<sid>. Пока намерение ждёт оплаты, статус
   обновляется раз в 5 секунд; после «Оплачено» начисления и квитанции ребёнка перезапрашиваются. Чужое или несуществующее
   намерение — 404 с сервера. Страницу провайдера можно открыть снова, пока намерение не истекло. */
import { ChevronLeft, ExternalLink } from 'lucide-react'
import { useEffect } from 'react'
import { useTranslation } from 'react-i18next'
import { useDispatch } from 'react-redux'
import { Link, useParams, useSearchParams } from 'react-router'
import type { AppDispatch } from '@/app/store'
import { Button } from '@/components/ui/button'
import { Fact, ListEmpty } from '@/global/components/list-states'
import { Panel } from '@/global/components/Panel'
import { QueryError } from '@/global/components/QueryError'
import { StatusBadge } from '@/global/components/StatusBadge'
import { useDates } from '@/lib/dates'
import { formatMoney } from '@/lib/format'
import { parentApi, useChildPaymentIntentQuery } from '../api/parentApi'
import { INTENT_TONE } from './payments'

const POLL_MS = 5000

export function PaymentStatus() {
  const { t } = useTranslation()
  const dates = useDates()
  const dispatch = useDispatch<AppDispatch>()
  const iid = Number(useParams().iid)
  const sid = Number(useSearchParams()[0].get('child'))
  const valid = Number.isInteger(iid) && iid > 0 && Number.isInteger(sid) && sid > 0
  const q = useChildPaymentIntentQuery({ sid, iid }, { skip: !valid, pollingInterval: POLL_MS, skipPollingIfUnfocused: true })
  const intent = q.data
  const waiting = intent?.status === 'created'
  const paid = intent?.status === 'paid'

  useEffect(() => {
    if (!paid) return
    dispatch(
      parentApi.util.invalidateTags([
        { type: 'Charges', id: sid },
        { type: 'Finance', id: sid },
      ]),
    )
  }, [paid, sid, dispatch])

  const back = `/parent/finance?child=${sid}`
  return (
    <div className="flex flex-col gap-4">
      <Link to={back} className="inline-flex items-center gap-1 self-start text-xs font-semibold text-brand hover:underline">
        <ChevronLeft className="size-4" aria-hidden />
        {t('parent.intent.back')}
      </Link>
      <Panel className="flex flex-col gap-4 p-4 sm:p-6">
        {!valid ? (
          <ListEmpty text={t('parent.intent.notFound')} />
        ) : q.error && !intent ? (
          <QueryError error={q.error} onRetry={() => q.refetch()} />
        ) : !intent ? (
          <div className="h-32 animate-pulse rounded-xl bg-slate-100" aria-busy />
        ) : (
          <>
            <div className="flex flex-wrap items-start justify-between gap-2">
              <h2 className="text-base font-bold text-heading">{t('parent.intent.title')}</h2>
              <StatusBadge tone={INTENT_TONE[intent.status] ?? 'slate'}>{t(`parent.intent.status.${intent.status}`, { defaultValue: intent.status })}</StatusBadge>
            </div>
            <p className="text-sm text-slate-600" aria-live="polite">
              {t(`parent.intent.text.${intent.status}`, { defaultValue: '' })}
            </p>
            <dl className="grid grid-cols-2 gap-3">
              <Fact label={t('parent.intent.amount')}>{formatMoney(intent.amount)}</Fact>
              <Fact label={t('parent.intent.order')}>
                <span className="break-all">{intent.orderRef}</span>
              </Fact>
              <Fact label={t('parent.intent.created')}>{dates.dateTime(intent.createdAt)}</Fact>
              {paid && intent.paidAt ? (
                <Fact label={t('parent.intent.paidAt')}>{dates.dateTime(intent.paidAt)}</Fact>
              ) : (
                waiting && intent.expiresAt && <Fact label={t('parent.intent.expires')}>{dates.dateTime(intent.expiresAt)}</Fact>
              )}
            </dl>
            <div className="flex flex-col gap-2 sm:flex-row">
              {waiting && intent.redirectUrl && (
                <Button asChild size="lg">
                  <a href={intent.redirectUrl} target="_blank" rel="noopener noreferrer">
                    {t('parent.intent.open')}
                    <ExternalLink className="size-4" aria-hidden />
                  </a>
                </Button>
              )}
              <Button asChild variant="outline" size="lg">
                <Link to={back}>{t('parent.intent.toCharges')}</Link>
              </Button>
            </div>
          </>
        )}
      </Panel>
    </div>
  )
}
